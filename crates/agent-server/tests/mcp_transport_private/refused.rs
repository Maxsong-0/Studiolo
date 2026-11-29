// 握手被处理器拒绝之后（BUG-062）：原因原样到客户端，会话、名额照常收回，rmcp 的内部错误不外传。

/// 发一次注定失败的握手，返回（状态码、正文），并核对没有会话号。
async fn refused_handshake(f: &Fixture, meta: Value) -> (u16, String) {
    let mut request = initialization();
    request["params"]["_meta"] = meta;
    let response = f
        .request(Some(&f.token), None, request)
        .send()
        .await
        .unwrap();
    let status = response.status().as_u16();
    assert!(response.headers().get("mcp-session-id").is_none());
    assert!(response.headers().get("www-authenticate").is_none());
    (status, response.text().await.unwrap())
}

fn message_of(body: &str) -> String {
    serde_json::from_str::<Value>(body).unwrap_or_else(|_| panic!("不是 JSON-RPC 应答：{body}"))
        ["error"]["message"]
        .as_str()
        .unwrap()
        .to_owned()
}

#[tokio::test]
async fn refused_handshakes_leave_no_session_and_give_the_only_slot_back() {
    let (f, manager) = bounded(Limits {
        total: 1,
        ..Limits::default()
    })
    .await;
    for _ in 0..3 {
        let (status, body) =
            refused_handshake(&f, json!({"studiolo.parent_instance": "01T265PARENT"})).await;
        assert_eq!((status, message_of(&body).as_str()), (200, "子实例需要有效策略平面"));
        empty(&manager).await;
    }
    let (session, _) = f.initialize(&f.token).await;
    assert!(manager.pool.find(&session).is_some());
    assert_eq!(manager.inner.sessions.read().await.len(), 1);
}

#[tokio::test]
async fn a_full_supply_answers_503_with_the_reason_and_recovers() {
    let (f, manager) = bounded(Limits::default()).await;
    let busy = manager
        .pool
        .reserve("claude", "digest", Instant::now())
        .unwrap();
    let held = (0..16)
        .map(|_| busy.enter_work().unwrap())
        .collect::<Vec<_>>();
    let (status, body) = refused_handshake(&f, json!({})).await;
    assert_eq!(
        (status, message_of(&body).as_str()),
        (503, "供给请求名额已满，请稍后重试")
    );
    drop(held);
    manager.discard(busy);
    empty(&manager).await;
    f.initialize(&f.token).await;
}

/// 明确拒绝的处理器；给了 `release` 就等它放行才答，好让会话先被关掉。
struct Refusing {
    entered: std::sync::Mutex<Option<tokio::sync::oneshot::Sender<()>>>,
    release: Option<Arc<tokio::sync::Semaphore>>,
}

impl rmcp::ServerHandler for Refusing {
    async fn initialize(
        &self,
        _: rmcp::model::InitializeRequestParams,
        _: rmcp::service::RequestContext<rmcp::RoleServer>,
    ) -> Result<rmcp::model::InitializeResult, rmcp::ErrorData> {
        if let Some(entered) = self.entered.lock().unwrap().take() {
            entered.send(()).unwrap();
        }
        if let Some(release) = &self.release {
            let _released = release.acquire().await.unwrap();
        }
        Err(rmcp::ErrorData::invalid_params("夹具拒绝", None))
    }
}

/// 起一个真 rmcp 处理器并发出握手；返回（会话绑定、等结果的任务、服务任务）。
async fn serve_refusing(
    manager: &Arc<Manager>,
    handler: Refusing,
) -> (
    Arc<super::Binding>,
    tokio::task::JoinHandle<bool>,
    tokio::task::JoinHandle<bool>,
) {
    let binding = manager
        .pool
        .reserve("claude", "digest", Instant::now())
        .unwrap();
    let (id, transport) = REQUEST_BINDING
        .scope(binding.clone(), manager.create_session())
        .await
        .unwrap();
    let serving =
        tokio::spawn(async move { rmcp::serve_server(handler, transport).await.is_err() });
    let caller = manager.clone();
    let initializing = tokio::spawn(async move {
        caller
            .initialize_session(&id, serde_json::from_value(initialization()).unwrap())
            .await
            .is_err()
    });
    (binding, initializing, serving)
}

#[tokio::test]
async fn the_handlers_own_refusal_is_kept_word_for_word_for_the_gate() {
    let manager = bare_manager();
    let (binding, initializing, serving) = serve_refusing(
        &manager,
        Refusing {
            entered: std::sync::Mutex::new(None),
            release: None,
        },
    )
    .await;
    assert!(initializing.await.unwrap(), "被拒绝的握手不能算会话建成");
    assert_eq!(
        serde_json::to_value(binding.refusal().unwrap()).unwrap(),
        json!({"jsonrpc": "2.0", "id": 1, "error": {"code": -32602, "message": "夹具拒绝"}})
    );
    assert!(!binding.live(Instant::now()));
    assert!(serving.await.unwrap());
    manager.discard(binding);
    empty(&manager).await;
}

#[tokio::test]
async fn closing_the_session_first_leaves_no_reason_even_when_the_handler_refuses_later() {
    // 关闭时合成的「MCP 初始化已关闭」和迟到的拒绝都不是这次握手的结论：客户端只该拿到 503。
    let manager = bare_manager();
    let (entered, ready) = tokio::sync::oneshot::channel();
    let release = Arc::new(tokio::sync::Semaphore::new(0));
    let (binding, initializing, serving) = serve_refusing(
        &manager,
        Refusing {
            entered: std::sync::Mutex::new(Some(entered)),
            release: Some(release.clone()),
        },
    )
    .await;
    ready.await.unwrap();
    manager.discard(binding.clone());
    assert!(initializing.await.unwrap());
    assert!(binding.refusal().is_none());
    release.add_permits(1);
    assert!(serving.await.unwrap());
    assert!(binding.refusal().is_none());
    empty(&manager).await;
}

/// 握手交给内层之后、应答之前发生的事。
#[derive(Clone, Copy)]
enum Meanwhile {
    Nothing,
    TokenRevoked,
    IdentityStoreBreaks,
}

/// 门禁怎么应答一次没建成的握手：`refused` 是处理器报的错（没有就是会话没能建立），
/// 内层自己一律像 rmcp 那样回 500 加会话号。返回（状态码、正文、拒绝审计的原因）。
async fn failed_handshake_through_the_gate(
    refused: Option<rmcp::ErrorData>,
    meanwhile: Meanwhile,
) -> (u16, String, Vec<String>) {
    let manager = bare_manager();
    let shared = manager.clone();
    // 夹具建好之后才知道私有目录在哪；内层的闭包经它拿路径。
    let data = Arc::new(std::sync::OnceLock::<std::path::PathBuf>::new());
    let store_path = data.clone();
    let f = fixture_with_router(move |app| {
        let state = Arc::new(super::TransportState {
            app: app.clone(),
            manager: shared,
            requests: Arc::new(tokio::sync::Semaphore::new(16)),
        });
        let inner = app.clone();
        axum::Router::new()
            .route(
                "/mcp",
                axum::routing::any(move || {
                    let (app, refused, data) = (inner.clone(), refused.clone(), store_path.clone());
                    async move {
                        if let Some(error) = refused {
                            let id = serde_json::from_value(json!(1)).unwrap();
                            let answer =
                                rmcp::model::ServerJsonRpcMessage::error(error, Some(id));
                            REQUEST_BINDING.with(|binding| binding.note_refusal(&answer));
                        }
                        match meanwhile {
                            Meanwhile::Nothing => {}
                            Meanwhile::TokenRevoked => assert!(
                                app.store
                                    .revoke_type("claude", "2026-09-12T00:00:01Z")
                                    .unwrap()
                            ),
                            Meanwhile::IdentityStoreBreaks => {
                                set_identity_store_mode(data.get().unwrap(), 0o640);
                            }
                        }
                        axum::response::IntoResponse::into_response((
                            axum::http::StatusCode::INTERNAL_SERVER_ERROR,
                            "Encounter an error when create stream: Session not found: 01T265DEAD",
                        ))
                    }
                }),
            )
            .layer(axum::middleware::from_fn_with_state(
                state,
                super::gate::gate,
            ))
            .layer(axum::middleware::from_fn_with_state(
                (app, crate::auth::Entrance::Mcp),
                crate::auth::require_bearer,
            ))
    })
    .await;
    data.set(f.data.clone()).unwrap();
    let response = f
        .request(Some(&f.token), None, initialization())
        .send()
        .await
        .unwrap();
    let status = response.status().as_u16();
    assert!(response.headers().get("www-authenticate").is_none());
    let body = response.text().await.unwrap();
    set_identity_store_mode(&f.data, 0o600);
    empty(&manager).await;
    let reasons = f
        .ledger()
        .query(&AuditFilter::default().with_action("agent.action_denied"))
        .unwrap()
        .into_iter()
        .map(|event| event.event().payload().as_value()["reason"].as_str().unwrap().to_owned())
        .collect();
    (status, body, reasons)
}

#[tokio::test]
async fn the_gate_answers_a_refusal_with_its_reason_and_everything_else_with_a_bare_503() {
    const BARE: &str = "MCP 请求或会话不可用";
    let refused = || rmcp::ErrorData::invalid_params("夹具拒绝", None);
    let unavailable = || rmcp::ErrorData::internal_error("夹具暂不可用", None);
    let reply = |code: i64, message: &str| {
        json!({"jsonrpc": "2.0", "id": 1, "error": {"code": code, "message": message}}).to_string()
    };
    for (error, meanwhile, status, body, reasons) in [
        (Some(refused()), Meanwhile::Nothing, 200, Some((-32602, "夹具拒绝")), &[][..]),
        (Some(unavailable()), Meanwhile::Nothing, 503, Some((-32603, "夹具暂不可用")), &[]),
        // 原因只给凭据仍然有效的一方。
        (Some(refused()), Meanwhile::TokenRevoked, 503, None, &[]),
        (Some(refused()), Meanwhile::IdentityStoreBreaks, 503, None, &["identity_unavailable"]),
        // 会话没能建立：途中被吊销的也是 503，不是 401。
        (None, Meanwhile::Nothing, 503, None, &[]),
        (None, Meanwhile::TokenRevoked, 503, None, &[]),
    ] {
        let expected = body.map_or_else(|| BARE.to_owned(), |(code, text)| reply(code, text));
        let got = failed_handshake_through_the_gate(error, meanwhile).await;
        let parsed = |text: &str| serde_json::from_str::<Value>(text).ok();
        assert_eq!(got.0, status);
        // JSON 对象的键序不作约定，按值比；不是 JSON 的按原文比。
        match parsed(&expected) {
            Some(value) => assert_eq!(parsed(&got.1), Some(value)),
            None => assert_eq!(got.1, expected),
        }
        assert_eq!(got.2, reasons);
    }
}

#[tokio::test]
async fn the_sdks_own_verdict_on_a_bad_request_still_reaches_the_client() {
    // 4xx 是 rmcp 对请求本身的判断（这里是 Accept 不全），不能跟着它的内部错误一起变成 503。
    let (f, manager) = bounded(Limits {
        total: 1,
        ..Limits::default()
    })
    .await;
    let half_accepting = |session: Option<&str>, body: Value| {
        let mut request = f
            .client
            .post(&f.base)
            .bearer_auth(&f.token)
            .header("Accept", "application/json")
            .header("Content-Type", "application/json")
            .header("MCP-Protocol-Version", "2025-11-25")
            .body(body.to_string());
        if let Some(session) = session {
            request = request.header("Mcp-Session-Id", session);
        }
        request.send()
    };
    let refused = half_accepting(None, initialization()).await.unwrap();
    assert_eq!(refused.status(), 406);
    assert!(!refused.text().await.unwrap().is_empty());
    empty(&manager).await;
    let (session, _) = f.initialize(&f.token).await;
    let list = json!({"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {}});
    let refused = half_accepting(Some(&session), list).await.unwrap();
    assert_eq!(refused.status(), 406);
    assert!(manager.pool.find(&session).is_some(), "请求写错不该丢会话");
    assert!(!is_error(
        &f.call(&f.token, &session, 3, "handshake", json!({})).await
    ));
}
