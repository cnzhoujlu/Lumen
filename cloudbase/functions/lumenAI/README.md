# lumenAI

受控 AI 代理。客户端只调用这个云函数，模型 Key 只存在于云函数环境变量。

## 环境变量

在 CloudBase 控制台 → 云函数 → `lumenAI` → 函数配置 → 环境变量中设置：

| 变量 | 说明 |
| --- | --- |
| `DEEPSEEK_API_KEY` | 模型 Key，只允许保存在服务端；不要写入代码、客户端或仓库 |
| `LUMEN_AI_ALLOWED_USER_IDS` | 允许调用 AI 的用户 ID，逗号分隔 |

模型固定为 `deepseek-flash`，读图与读文共用。

## 最小权限

- 客户端不保存任何模型 Key；
- 云函数校验 CloudBase 登录用户，只有 `LUMEN_AI_ALLOWED_USER_IDS` 内的用户可调用；
- 不在日志、返回值或错误信息中输出 Key；
- 不把 Key 写入 `cloudbaserc.json` 并提交；部署时使用受控的临时配置，部署后删除。

## 部署

```bash
tcb fn deploy lumenAI --dir cloudbase/functions --force -e <envId>
```

部署后确认环境变量已设置，再用授权账号测试：

```text
POST /v1/functions/lumenAI
Authorization: Bearer <用户登录 token>
{ "accessToken": "<同一 token>", "messages": [...] }
```

普通账号应返回 `forbidden`。
