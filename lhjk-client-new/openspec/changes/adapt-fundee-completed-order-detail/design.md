# Design: 已完成订单详情 UI

## 页面结构（对齐 funde PaidOrderDetailView）

```
┌─────────────────────────────────────────┐
│ 导航栏 · 订单详情                        │
├─────────────────────────────────────────┤
│ [状态卡] 已完成 + 图标                   │
│ [提示条] 订单已完成，感谢您的信任          │
├─────────────────────────────────────────┤
│ [退款/售后信息] 条件展示                  │
├─────────────────────────────────────────┤
│ [套餐卡] 封面 + 机构 + 名称 + 卖点        │
│ [商品明细] 条件展示                      │
├─────────────────────────────────────────┤
│ [收货地址] 快递订单 + 有地址时            │
│ [物流信息] 快递 + 有商品行时              │
│ [自提信息] 自提 + 有商品行时              │
│ [服务机构/自提地址] 自提或服务类订单       │
├─────────────────────────────────────────┤
│ [费用明细]                               │
│ [订单信息]                               │
└─────────────────────────────────────────┘
```

## 区块可见性

| 区块 | 条件 |
|------|------|
| 收货地址 | `typeOrder == 1` 且 `receiver/phone/address` 任一非空 |
| 物流信息（快递） | `typeOrder == 1` 且 `detailLines` 非空 |
| 自提信息 | `typeOrder == 0` 且 `detailLines` 非空 |
| 服务机构 | `typeOrder == 0`（自提） |
| 退款/售后信息 | `showsAfterSaleInfoCard`（沿用现有规则） |

## 物流信息行（OrderLogisticsInfoSection 映射）

数据源：`shoppingCartPackageDetailList` → `OrderDetailPackageLineBO`

| API 字段 | 展示 |
|----------|------|
| `commodityName` / `packageName` | 商品标题 |
| 快递 `shipmentStatus` `1` | 印章「待发货」`order_detail_stamp_pending_ship` |
| 快递 `shipmentStatus` `2` | 印章「已发货」`order_detail_stamp_shipped` |
| 自提 `shipmentStatus` `1` | 印章「待自提」`order_detail_stamp_pending_pickup` |
| 自提 `shipmentStatus` `2` | 印章「已自提」`order_detail_stamp_pickuped` |
| `presetDeliveryTime` | 待发货/待自提副文案 |
| 商品行 `logisticsVendor` + `logisticsNumber` | 快递已发货副文案。单号用本行；公司名用汉字（与订单同一家时用 `logisticsChineseName`，否则查物流字典 `1372449897873281024`）。副文案可换行 |

自提待履约副文案（`typeOrder == 0` 且 `shipmentStatus != 2`）：`预计 {presetDeliveryTime} 完成备货，可自提`

## 收货地址 / 服务机构

**收货地址**（对齐 funde address-row）：
- 左侧 location 图标（info-soft 底）
- 姓名 + 手机（`fdBody` semibold）
- 详细地址（`fdCaption` subtext）

**服务机构**（对齐 funde institution-card）：
- 标题：自提 →「自提地址」；否则「服务机构」
- 机构名 + building 图标
- 地址文案
- 全宽「联系机构」按钮（image + 文字居中）

## 退款/售后信息

对齐 `OrderAfterSaleInfoCard.vue`：
- 标题「退款/售后信息」在卡片内
- 行样式与订单信息一致：`fdBody`、行高 40pt
- 退款金额：`fdDangerSoft` 底 + `fdDanger` 金额 `fdNumM`

## 技术决策

- 物流仅统计 `shipmentStatus != nil` 的商品行；每行印章看 `shipmentStatus` + `typeOrder`（快递：待发货/已发货；自提：待自提/已自提）；详情预览 + 发货/自提记录入口
- 发货记录子页路由 `/orders/shipment-records`
- 联系机构：有 `phone` 时 `tel:`，否则 Toast
- `OrderDetailFulfillmentView` 保留文件但详情页不再使用，避免影响其他引用
