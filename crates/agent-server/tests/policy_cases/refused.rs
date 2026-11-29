//! 子实例握手失败（BUG-062）：确定的拒绝是 200 的 JSON-RPC 错误，策略库这一刻读不到是 503、正文是同一条错误。
use super::*;

/// 带父实例握手，等它失败：返回（状态码、错误码、原因）。任何失败都不给会话号。
async fn failed_handshake(f: &Fixture, parent: Option<&str>) -> (u16, i64, String) {
    let mut params = json!({"protocolVersion": "2025-11-25", "capabilities": {},
        "clientInfo": {"name": "contract", "version": "0"}});
    if let Some(parent) = parent {
        params["_meta"] = json!({"studiolo.parent_instance": parent});
    }
    let response = f
        .request(
            None,
            json!({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": params}),
        )
        .send()
        .await
        .unwrap();
    let status = response.status().as_u16();
    assert!(response.headers().get("mcp-session-id").is_none());
    let body = response.text().await.unwrap();
    let error = serde_json::from_str::<Value>(&body)
        .unwrap_or_else(|_| panic!("不是 JSON-RPC 应答：{status} {body}"))["error"]
        .clone();
    (
        status,
        error["code"].as_i64().unwrap(),
        error["message"].as_str().unwrap().to_owned(),
    )
}

fn granted(f: &Fixture) -> PolicyStore {
    let policy = f.policy();
    publish(
        &policy,
        PolicyKind::CapabilitySet,
        "claude",
        Some(&capability(&["项目/Alpha"], &[], true)),
    );
    policy
}

#[tokio::test]
async fn a_bad_parent_is_refused_with_its_own_reason_and_never_retried() {
    let f = fixture().await;
    f.store().upgrade_child_instances().unwrap();
    granted(&f);
    let store = f.store();
    store.issue_type("codex", NOW).unwrap();
    let foreign = store
        .register_instance("codex", "别的类型", NOW)
        .unwrap()
        .id;
    // 父链已经到顶：再往下挂一层就超过最大深度。
    let mut deepest = store.register_instance("claude", "根", NOW).unwrap().id;
    for session in ["子", "孙", "曾孙"] {
        deepest = store
            .register_child_instance("claude", &deepest, session, NOW)
            .unwrap()
            .id;
    }
    let before = store.instances(100).unwrap().len();
    for (parent, reason) in [
        ("01T265MISSINGPARENT000000", "父实例无效"),
        (foreign.as_str(), "父实例类型不匹配"),
        (deepest.as_str(), "父实例无效"),
    ] {
        assert_eq!(
            failed_handshake(&f, Some(parent)).await,
            (200, -32602, reason.to_owned())
        );
    }
    assert_eq!(store.instances(100).unwrap().len(), before);
    assert!(
        f.ledger()
            .query(&AuditFilter::default().with_action("agent_instance.registered"))
            .unwrap()
            .is_empty()
    );
    f.initialize().await.unwrap();
}

#[tokio::test]
async fn a_child_is_refused_until_the_identity_store_is_upgraded() {
    let f = fixture().await;
    granted(&f);
    let (_, root) = f.initialize().await.unwrap();
    assert_eq!(
        failed_handshake(&f, Some(&Fixture::instance_of(&root))).await,
        (200, -32600, "子实例需要先升级身份库".to_owned())
    );
}

#[tokio::test]
async fn an_unreadable_policy_store_answers_503_with_the_reason_and_recovers() {
    let f = fixture().await;
    granted(&f);
    let policy = f.policy.clone();
    fs::set_permissions(&policy, fs::Permissions::from_mode(0o750)).unwrap();
    let failed = failed_handshake(&f, None).await;
    fs::set_permissions(&policy, fs::Permissions::from_mode(0o700)).unwrap();
    assert_eq!(
        failed,
        (503, -32603, "策略库不可用，本次拒绝供给".to_owned())
    );
    f.initialize().await.unwrap();
}

/// 读黑板途中策略换了版本（白名单不变、收窄都算）：这份路牌作废，重试就能拿到新的，所以不是确定的拒绝。
#[tokio::test]
async fn a_policy_change_while_reading_the_board_answers_503_and_a_retry_succeeds() {
    use std::sync::{Arc, Mutex, OnceLock};
    let temp = TempDir::new_in(fs::canonicalize("/tmp").unwrap()).unwrap();
    let socket = temp.path().join("board.sock");
    let listener = tokio::net::UnixListener::bind(&socket).unwrap();
    // 假黑板每答一次，先照这张单子发布一版能力集；发完就只答空清单。
    let versions = Arc::new(Mutex::new(Vec::<String>::new()));
    let policy_dir = Arc::new(OnceLock::<std::path::PathBuf>::new());
    let (pending, directory) = (versions.clone(), policy_dir.clone());
    let app = axum::Router::new().route(
        "/internal/board",
        axum::routing::post(move || {
            let (pending, directory) = (pending.clone(), directory.clone());
            async move {
                let next = pending.lock().unwrap().pop();
                if let Some(body) = next {
                    let store = PolicyStore::open_existing(directory.get().unwrap()).unwrap();
                    publish(&store, PolicyKind::CapabilitySet, "claude", Some(&body));
                }
                axum::Json(json!([]))
            }
        }),
    );
    let server = tokio::spawn(async move {
        axum::serve(listener, app).await.unwrap();
    });
    let f = fixture_with_board(Some(socket)).await;
    policy_dir.set(f.policy.clone()).unwrap();
    let both = ["项目/Alpha", "项目/Beta"];
    publish(
        &f.policy(),
        PolicyKind::CapabilitySet,
        "claude",
        Some(&capability(&both, &[], true)),
    );
    let changed = (
        503,
        -32603,
        "读取黑板期间策略发布了新版本，本次拒绝供给，请重试".to_owned(),
    );
    for next in [
        capability(&both, &[], false),
        capability(&["项目/Beta"], &[], false),
    ] {
        versions.lock().unwrap().push(next);
        assert_eq!(failed_handshake(&f, None).await, changed);
    }
    // HTTP 文本兜底同一条路：也是 503，不冒充会话失效或参数错。
    versions
        .lock()
        .unwrap()
        .push(capability(&["项目/Beta"], &[], true));
    let text = f
        .client
        .get(format!("{}/handshake", f.read_base))
        .bearer_auth(&f.token)
        .send()
        .await
        .unwrap();
    assert_eq!(text.status(), 503);
    assert!(versions.lock().unwrap().is_empty());
    f.initialize().await.unwrap();
    server.abort();
}
