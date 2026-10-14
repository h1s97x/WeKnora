# 上游同步

本仓库是 [Tencent/WeKnora](https://github.com/Tencent/WeKnora) 的同步镜像，
通过 `.cnb.yml` 流水线把上游代码同步过来，支持**自动**与**手动**两种方式。

## 自动同步

`.cnb.yml` 中配置了定时任务，每天 **03:30（Asia/Shanghai）** 自动拉取上游 `main`
并快进推进本仓库 `main`：

```yaml
main:
  "crontab: 30 3 * * *":
    - name: sync-upstream-scheduled
```

- 定时任务的执行身份是**最后修改该配置的用户**，若该用户被移出仓库，任务会失败。
  重新推送一次配置即可更新负责人。
- 定时任务的 `CNB_TOKEN` 权限限定在当前仓库，同步到本仓库正好够用。

## 手动同步

在「代码 → 分支详情页」点击 **同步上游** 按钮即可按需触发，支持两个输入项：

| 输入项 | 说明 |
| --- | --- |
| 同步分支 | 目标分支，默认 `main` |
| 强制覆盖 | 选「是」时强制对齐上游，**丢弃本地提交** |

> 按钮配置在 `.cnb/web_trigger.yml`，事件为 `web_trigger_sync_upstream`。

## 同步逻辑

同步脚本 `scripts/sync-upstream.sh` 的行为：

1. 添加/更新 `upstream` 远端，`git fetch` 上游全部分支
2. 比较本地与上游：
   - 已是最新 → 直接退出
   - 可快进 → 直接推进（**不产生额外提交**，保持与上游一致）
   - 本地领先或已分叉 → 默认**跳过**并提示；仅在 `FORCE=true` 时强制对齐

这样默认行为永远安全：不会静默覆盖你在 fork 上的本地改动。

## 配置上游地址

默认上游为 `https://github.com/Tencent/WeKnora.git`，可设置仓库环境变量 `UPSTREAM_URL` 覆盖，
无需改动流水线文件。

## 本地使用

```bash
# 快进同步（默认，安全）
bash scripts/sync-upstream.sh main

# 强制对齐上游
FORCE=true bash scripts/sync-upstream.sh main

# 同步其他分支
bash scripts/sync-upstream.sh dev
```

可选环境变量：`UPSTREAM_URL`、`UPSTREAM_BRANCH`、`TARGET_REMOTE`、`FORCE`。
