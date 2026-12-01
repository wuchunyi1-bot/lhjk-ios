# Design: 体重 H5 体脂秤状态横条

## 文档来源（只读）

| 文档 | 路径（funde-client） | iOS 采纳 |
|------|---------------------|----------|
| 体重 PRD | `docs/v0.1/pages/health/metrics/weight.md` §6.6 | 横条文案、未绑定/连接中视觉 |
| SCALE PRD v1.1 | `docs/.archive/app健康prd/智能体脂秤设备连接与测量_PRD_v1.1.md` §5.1–5.2 | 绑定≠连接≠测量；离开模块断连 |
| 健康模块 | `docs/v0.1/modules/health.md` | 体重模块边界 |
| OKOK 管道 | 本仓库 `openspec/changes/ble-device-pipeline-okok-scale/` | 广播扫描、无 GATT |

**冲突处理**：v1.1 禁止进页自动 GATT 连接；OKOK 为广播秤无连接步骤。iOS 将「连接中/已连接」统一映射为**广播监听会话**（`ScaleBleSessionService.isActive`），横条文案沿用 weight.md「正在连接，请轻踩唤醒设备」。

## 概念映射（PRD → iOS）

| PRD 概念 | iOS 实现 |
|----------|----------|
| 绑定 `BOUND` | `UserDefaults` `fd_okok_bound_mac` / 首次锁定写入 |
| 未绑定 `UNBOUND` | 无绑定 MAC 且无锁定历史 |
| 正在连接 | 已绑定且本次扫描还没收到匹配广播：横条「正在连接，请轻踩唤醒设备」 |
| 已连接 | 本次扫描已收到匹配广播：横条「{设备名}·已连接」，直到这次扫描结束 |
| 搜索动画 | 尚未扫到设备时横条转圈 |
| 离开体重首页 / 进后台 / 关蓝牙 | 停止体重页扫描 |
| 进入绑定页 | 停止体重页扫描；绑定页单独扫描。离开绑定页后若体重页还在则恢复 |
| 测量锁定 | `OKOKScaleEvent.locked` → `saveOrUpdateMonitorData`，扫描不停止，`ble.synced`（含 `monitorId`） |
| 设备管理入口 | 横条「去绑定」与已绑定点击 → `/health/scale/devices` |

## 架构

```
WebViewController (enablesWeightBle=true)
  ├── WeightScaleBleStatusCoordinator → WeightScaleBleStatusBarView
  └── WKWebView (H5 #/weight…)
        └── FundeNativeBridge (enablesWeightBle=true)
              └── ScaleBleSessionService (BLL)
                    └── OKOKBroadcastScaleHandler (DAL)
```

- **PL** 只调 BLL `ScaleBleSessionService`；不直连 `BluetoothManager`
- **设备绑定/上报** 由 `EquipmentBindService`（`BLL/Health`）封装 Apifox 已发布 path；流程图新 path 待文档后再接
- **其它 H5** 仍用 `WebViewController(enablesWeightBle: false)`：注册 `FundeNative` 供套餐 Bridge 共存，但**不**订阅 `statusPublisher`

## 横条 UI 状态

| 条件 | 展示 | 点击 |
|------|------|------|
| 蓝牙不可用 | 提示开启蓝牙/权限 | 无跳转 |
| `!bound` | 白卡：秤图标 +「您尚未绑定体脂秤」+ 描边「去绑定」（Figma `4449:11585`） | `/health/scale/devices` |
| 已绑定且本次扫描已收到匹配广播 | 白卡：「{设备名}·已连接」+ 右箭头 | 整卡 → `/health/scale/devices` |
| 已绑定但本次扫描还没收到广播 | 白卡：旋转图标、「正在连接，请轻踩唤醒设备」 | 持续扫描；不展示「未连接」 |

## Bridge 约定（不变字段）

`ble.getStatus` / `ble.statusChange` payload：

```json
{
  "metric": "weight",
  "bound": true,
  "connected": true,
  "deviceName": "OKOK体脂秤",
  "lastSyncAt": "今天 08:30"
}
```

- `connected`：**监听会话中**，非 GATT 链路
- `ble.getStatus`：**不再**调用 `startSession()`；会话由体重宿主 VC 生命周期管理
- `ble.openManager`：跳转 `/health/scale/devices`，不隐式开扫

## 路由

`HealthRoutes` 在 `metricKey == "weight"` 时返回 `WebViewController(..., enablesWeightBle: true)`，其余指标仍 `enablesWeightBle: false`。

`/health/scale/devices` → `ScaleDeviceSelectViewController`（体重设备选择 / 我的设备）。

## 设备选择 / 我的设备

对齐 funde-client 选择设备 + 我的设备两页，用同一原生页按接口数据切换。

```
WeightScaleBleStatusCoordinator（去绑定 / 已绑定点击）
        ↓
ScaleDeviceSelectViewController
        ↓ ViewModel
EquipmentBindService
  ├── GET  getEquipmentUserByParam  type=3
  └── POST getEquipmenByApp         type=3
```

| 绑定列表 | UI |
|----------|-----|
| 空 | 标题「选择设备」；只展示可绑定型号；无添加按钮 |
| 非空 | 标题「选择设备」；已绑卡片 + 底部「添加设备」；点击 push `/health/scale/devices/add` |

点击型号卡：`bluetoothName=OKOK` → `/health/scale/bind`；其它 Toast「暂不支持该设备」。选择页不扫描。解绑走 `deleteEquipmentUserById`。

## 设备绑定（OKOK）

```
ScaleDeviceSelectViewController  点击 OKOK
        ↓
ScaleDeviceBindViewController
        ↓ 第一帧 OKOK 广播（停扫）
EquipmentBindService
  ├── GET  checkEquipmentVaild     equipmentType + mac
  ├── GET  checkEquipmentBind      mac（isSuccess=true 已绑定）
  └── POST bindEquipment           未绑定时
        ↓ 成功
pop 体重 H5 主页（不上报；锁定后才 saveWeightBluetoothMonitor）
```

## 原生体重报告页（有阻抗）

锁定且 `impedance > 0` 后，先 `getWeightHomePageData` 成功再进入 `WeightScaleResultViewController`（Figma `5175:12518`）。记录已由 `saveOrUpdateMonitorData` 入库。

| 按钮 | 行为 |
|------|------|
| 保存 | 不再次保存；不删除；`pop` 回体重 H5，扫描按体重页规则继续 |
| 重新测量 | `EquipmentBindService.deleteMonitorData` → 成功则 `pop`；失败 Toast 并停留 |

```
WeightScaleResultViewController
        ↓ ViewModel
EquipmentBindService.deleteMonitorData(monitorId)
        DELETE /v1/monitor/delMonitorDataByMonitorId?monitorId=
```

## Risks

- H5 若仍自绘横条可能重复 → 本期原生横条叠在 WebView 上方，H5 可后续隐藏自绘层
- 体重页被非绑定页面盖住时扫描继续；进入绑定页会停掉体重页扫描，返回后再按 MAC 恢复。进后台或关闭蓝牙会停扫
