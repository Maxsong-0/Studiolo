// 握手失败（BUG-062）：处理器报的错要原样到客户端，不能变成 rmcp 的 500 加会话号。
// 确定的拒绝回 200 的 JSON-RPC 错误，暂时的故障回 503、正文是同一条 JSON-RPC 错误：
// Claude Code 2.1.332 见到 5xx 会自动重试三次，见到 JSON-RPC 错误不重试、直接显示原因。
// 父实例那几种拒绝要接策略平面，在 `policy_cases/refused.rs`；名额与会话回收在 `mcp_transport_private/refused.rs`。

/// 发一次握手，等它失败：返回状态码和整条 JSON-RPC 应答。任何失败都不给会话号、不许缓存。
async fn failed_handshake(f: &Fixture, meta: Value) -> (u16, Value) {
    let response = f
        .request(
            Some(&f.token),
            None,
            json!({"jsonrpc": "2.0", "id": "握手-1", "method": "initialize", "params": {
                "protocolVersion": "2025-11-25", "capabilities": {},
                "clientInfo": {"name": "contract", "version": "0"}, "_meta": meta
            }}),
        )
        .send()
        .await
        .unwrap();
    let status = response.status().as_u16();
    let headers = response.headers().clone();
    let body = response.text().await.unwrap();
    assert!(headers.get("mcp-session-id").is_none(), "{status} {body}");
    assert!(headers.get("www-authenticate").is_none(), "{status} {body}");
    assert_eq!(headers["cache-control"], "no-store");
    assert_eq!(headers["content-type"], "application/json", "{status} {body}");
    (status, serde_json::from_str(&body).unwrap())
}

/// 整条应答：请求号原样带回，除了错误码和原因什么都没有。
fn rpc_error(code: i64, message: &str) -> Value {
    json!({"jsonrpc": "2.0", "id": "握手-1", "error": {"code": code, "message": message}})
}

#[tokio::test]
async fn a_refused_handshake_answers_the_handlers_own_error_without_a_session() {
    let f = fixture().await;
    for (parent, code, message) in [
        (json!("01T265PARENT0000000000000"), -32600, "子实例需要有效策略平面"),
        (json!(7), -32602, "parent_instance必须为有效实例ID"),
        (json!(""), -32602, "parent_instance必须为有效实例ID"),
    ] {
        assert_eq!(
            failed_handshake(&f, json!({"studiolo.parent_instance": parent})).await,
            (200, rpc_error(code, message))
        );
    }
    // 一个实例都没铸；同一令牌接着握手照常成功。
    let registered = AuditFilter::default().with_action("agent_instance.registered");
    assert!(f.ledger().query(&registered).unwrap().is_empty());
    let (_, response) = f.initialize(&f.token).await;
    assert!(response["result"]["instructions"].is_string());
    assert_eq!(f.ledger().query(&registered).unwrap().len(), 1);
}

#[tokio::test]
async fn an_over_budget_signpost_fails_the_handshake_with_the_measured_tokens() {
    // 项目名同时占项目清单和能力段白名单，两处都不可裁剪。
    let projects = (0..180)
        .map(|index| format!("项目/P{index}{}", "x".repeat(150)))
        .collect::<Vec<_>>();
    let allow = projects.iter().map(String::as_str).collect::<Vec<_>>();
    let f = fixture_seeded(
        serve::router,
        |vault| {
            for project in &projects {
                write(
                    &vault.join(project).join("00-总览/INDEX.md"),
                    "# 总览\n\n| 项 | 当前值 |\n|---|---|\n| 当前版本 | v1 |\n",
                );
            }
        },
        &allow,
    )
    .await;
    let failed = failed_handshake(&f, json!({})).await;
    let exceeded = f
        .ledger()
        .query(&AuditFilter::default().with_action("handshake.budget_exceeded"))
        .unwrap();
    assert_eq!(exceeded.len(), 1, "{failed:?}");
    let payload = exceeded[0].event().payload().as_value().clone();
    let tokens = payload["token_count"].as_u64().unwrap();
    assert!(tokens > HARD_BUDGET_TOKENS as u64);
    assert_eq!(payload["limit"], HARD_BUDGET_TOKENS);
    // 重试没有用：不能回 5xx 引客户端再铸实例；原因里是实际量到的 token 数。
    assert_eq!(
        failed,
        (
            200,
            rpc_error(
                -32010,
                &format!("路牌 {tokens} token 超过硬预算 {HARD_BUDGET_TOKENS}，握手失败（二元验收）")
            )
        )
    );
    assert!(
        f.ledger()
            .query(&AuditFilter::default().with_action("handshake.served"))
            .unwrap()
            .is_empty()
    );
}

#[tokio::test]
async fn a_backup_freeze_answers_503_with_the_reason_and_the_next_handshake_recovers() {
    let f = fixture().await;
    let frozen = f
        .ledger()
        .quiesce_operations(std::time::Instant::now() + Duration::from_secs(2))
        .unwrap();
    assert_eq!(
        failed_handshake(&f, json!({})).await,
        (
            503,
            rpc_error(-32603, "备份冻结或操作准入不可用，请稍后重试")
        )
    );
    drop(frozen);
    let (_, response) = f.initialize(&f.token).await;
    assert!(response["result"]["instructions"].is_string());
}
