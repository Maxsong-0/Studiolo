//! 黑板权限在转发前与 canonical 提交端各复核一次。
use super::*;
use crate::board_client::BoardCallError;
use rmcp::ErrorData as McpError;
use studiolo_supply::audit::{self, Actor};

#[derive(Debug, serde::Deserialize, rmcp::schemars::JsonSchema)]
#[serde(deny_unknown_fields)]
#[schemars(crate = "rmcp::schemars")]
pub(super) struct BoardArgs {
    /// 白名单中的完整项目路径。
    pub project: String,
    /// list/get/presence/create/claim/heartbeat/handoff/return/cancel/number。
    pub operation: String,
    /// 严格结构化参数；自然语言请求被拒绝。
    pub request: serde_json::Value,
}

impl AgentSession {
    pub(super) async fn text_board(&self, args: BoardArgs) -> Result<String, McpError> {
        let _operation = self.begin_operation().await?;
        let grant = self.authorize("board")?;
        self.allowed_project(&grant, "board", &args.project)?;
        let policy = grant
            .policy
            .as_ref()
            .ok_or_else(|| McpError::invalid_request("黑板需要有效策略平面", None))?;
        let read = studiolo_policy::board_read_operation(&args.operation);
        if !read
            && (!policy.set.write.board || !policy.set.write.board_projects.contains(&args.project))
        {
            self.deny(grant.actor(), "board", "write_not_allowed");
            return Err(McpError::invalid_request("能力集未授予黑板写权限", None));
        }
        if !matches!(
            args.operation.as_str(),
            "list"
                | "get"
                | "presence"
                | "create"
                | "claim"
                | "heartbeat"
                | "handoff"
                | "return"
                | "cancel"
                | "number"
                | "batch.preview"
                | "batch.commit"
                | "batch.rollback"
                | "memory.preview"
        ) || !args.request.is_object()
        {
            return Err(McpError::invalid_params("黑板操作或结构化参数无效", None));
        }
        self.generation(&grant.instance, "board").await?;
        let client = self
            .state
            .board
            .as_ref()
            .ok_or_else(|| McpError::invalid_request("黑板权威服务尚未配置", None))?;
        let event = audit::content_read(
            Actor::instance(&grant.instance.agent_type, &grant.instance.id),
            &args.project,
            &policy.effective_hash,
            "board",
        )
        .map_err(|_| McpError::internal_error("审计构造失败", None))?;
        self.state
            .audit(event)
            .map_err(|_| McpError::internal_error("审计不可用", None))?;
        let request = serde_json::json!({
            "agent_type":grant.instance.agent_type, "instance_id":grant.instance.id,
            "project":args.project, "operation":args.operation, "request":args.request,
        });
        let response = client.call(&request).await.map_err(board_call_error)?;
        // 响应前再次复核，避免在排队与执行期间撤权后仍泄露黑板内容。
        let current = self.authorize("board")?;
        self.allowed_project(&current, "board", &args.project)?;
        if !read
            && current.policy.as_ref().is_none_or(|p| {
                !p.set.write.board || !p.set.write.board_projects.contains(&args.project)
            })
        {
            return Err(McpError::invalid_request(
                "返回前黑板写权限已收回；请刷新权威状态",
                None,
            ));
        }
        serde_json::to_string(&response)
            .map_err(|_| McpError::internal_error("黑板响应编码失败", None))
    }
}

/// 权威服务确定拒绝才是「请求无效」；这一刻读不出来是内部错误，AI 应稍后重试（BUG-037）。
fn board_call_error(error: BoardCallError) -> McpError {
    match error {
        BoardCallError::Rejected(message) => McpError::invalid_request(message, None),
        BoardCallError::Unavailable(message) => McpError::internal_error(message, None),
    }
}

impl AgentSession {
    pub(super) async fn board_signpost(
        &self,
        grant: &super::grant::Grant,
    ) -> Result<String, McpError> {
        let Some(client) = &self.state.board else {
            return Ok(NOT_CONNECTED.into());
        };
        let projects = grant
            .allowed
            .iter()
            .filter(|p| p.as_str().starts_with("项目/"));
        let mut items = Vec::new();
        for project in projects {
            let response = client
                .call(&serde_json::json!({
                    "agent_type": grant.instance.agent_type, "instance_id": grant.instance.id,
                    "project": project, "operation": "list", "request": {}
                }))
                .await
                .map_err(|_| McpError::internal_error("黑板权威服务不可用，A2A 协作暂停", None))?;
            // initialize 期间实例已登记、但还没发布到 `self.instance`：这里对这份显式身份
            // 重新核验，且不接受请求自带的 ID。
            if !self
                .state
                .store
                .type_is_active(&grant.instance.agent_type)
                .map_err(super::grant::identity_unavailable)?
                || self
                    .mcp
                    .as_ref()
                    .is_some_and(|binding| binding.stale(std::time::Instant::now()))
                || !self.binding_current()?
            {
                return Err(McpError::invalid_request("会话身份已失效", None));
            }
            let current = self.grant_for(&grant.instance, "board")?;
            // 先比版本再看白名单：途中换了版本（收窄白名单也算）这份路牌就作废，重试能拿到新的，
            // 所以是内部错误，不是确定的拒绝（握手时内部错误回 503，BUG-062）。
            if current.policy.as_ref().map(|p| &p.effective_hash)
                != grant.policy.as_ref().map(|p| &p.effective_hash)
            {
                return Err(McpError::internal_error(
                    "读取黑板期间策略发布了新版本，本次拒绝供给，请重试",
                    None,
                ));
            }
            self.allowed_project(&current, "board", project.as_str())?;
            items.extend(
                response
                    .as_array()
                    .ok_or_else(|| McpError::internal_error("黑板响应无效", None))?
                    .iter()
                    .cloned(),
            );
        }
        let mine = items
            .iter()
            .filter(|v| {
                v.pointer("/board/created_by_instance")
                    .and_then(serde_json::Value::as_str)
                    == Some(grant.instance.id.as_str())
                    && v.pointer("/board/definition/parent")
                        .is_some_and(|p| !p.is_null())
            })
            .collect::<Vec<_>>();
        let active = items
            .iter()
            .filter(|v| {
                v.get("holder").and_then(serde_json::Value::as_str)
                    == Some(grant.instance.id.as_str())
                    && v.pointer("/task/active_attempt")
                        .is_some_and(|v| !v.is_null())
                    && v.pointer("/attempt/lease_until_ms")
                        .and_then(serde_json::Value::as_i64)
                        .is_some_and(|until| until > jiff::Timestamp::now().as_millisecond())
            })
            .count();
        Ok(board_line(active, &mine))
    }
}

/// 没接黑板时的整行。
const NOT_CONNECTED: &str = "黑板实时状态：未接入，A2A 协作暂停。\n";

/// 拼黑板行（自带结尾换行）：逐个列我派出的子项，列出来太长就只报件数。
fn board_line(active: usize, mine: &[&serde_json::Value]) -> String {
    let mut line = format!("黑板实时状态：本实例持有 {active} 项。我派出的子项：");
    for item in mine {
        let name = item
            .pointer("/task/spec/title")
            .and_then(serde_json::Value::as_str)
            .unwrap_or("工作项")
            .chars()
            .take(40)
            .collect::<String>();
        let status = item
            .pointer("/task/status")
            .and_then(serde_json::Value::as_str)
            .unwrap_or("未知");
        let files = item
            .pointer("/board/receipt/artifacts")
            .and_then(serde_json::Value::as_array)
            .map_or(0, Vec::len);
        let elapsed = item
            .pointer("/board/receipt/elapsed_ms")
            .and_then(serde_json::Value::as_u64)
            .map(|ms| format!("{}秒", ms / 1000))
            .unwrap_or_else(|| "未回执".into());
        line.push_str(&format!("{name}/{status}/{files}文件/{elapsed}；"));
    }
    if mine.is_empty() {
        line.push_str("0 项");
    }
    if studiolo_supply::count_tokens(&line) > 200 {
        line = format!(
            "黑板实时状态：本实例持有 {active} 项；我派出的子项 {} 项，详情用 board list。",
            mine.len()
        );
    }
    line.push('\n');
    line
}

#[cfg(test)]
mod tests {
    use super::{NOT_CONNECTED, board_line};
    use studiolo_supply::{signpost::BOARD_LINE_RESERVE_UTF16, utf16_len};

    /// 会被客户端截的只有握手时的 `instructions`，那时实例刚铸造：没接黑板，或者名下 0 项。
    /// 这两种行改长到超过路牌给它留的余量，第 2 节开头就会被推出可见段（vault BUG-061）。
    #[test]
    fn handshake_lines_fit_the_room_the_signpost_reserves() {
        let fresh = board_line(0, &[]);
        // 和 `tests/signpost_visible_contract.rs` 的 BOARD 是同一句，改这里要同步改那里。
        assert_eq!(fresh, "黑板实时状态：本实例持有 0 项。我派出的子项：0 项\n");
        for line in [fresh.as_str(), NOT_CONNECTED] {
            assert!(line.ends_with('\n'), "{line:?}");
            assert!(utf16_len(line) <= BOARD_LINE_RESERVE_UTF16, "{line:?}");
        }
    }

    /// 列子项的行只出现在 `handshake` 工具的结果里：少就逐个列，太长只报件数。
    #[test]
    fn child_items_are_listed_until_the_line_gets_too_long() {
        let item = serde_json::json!({
            "task": {"spec": {"title": "修同步"}, "status": "active"},
            "board": {"receipt": {"artifacts": ["a", "b"], "elapsed_ms": 5000}},
        });
        assert_eq!(
            board_line(1, &[&item]),
            "黑板实时状态：本实例持有 1 项。我派出的子项：修同步/active/2文件/5秒；\n"
        );
        assert_eq!(
            board_line(1, &[&item; 40]),
            "黑板实时状态：本实例持有 1 项；我派出的子项 40 项，详情用 board list。\n"
        );
    }
}
