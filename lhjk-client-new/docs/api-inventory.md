# lhjk-client-new iOS — 网络接口全量清单

> 扫描范围：`lhjk-client-new/**/*.swift` 中经 `APIManager` / `OAuthAuthenticator` 发出的后端 HTTP 请求。  
> 扫描日期：2026-08-04（增补健康 Tab CMS / 监测卡片 4 接口；此前 2026-08-03 修订）  
> Apifox 项目分享：https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/（**只读**，禁止修改 Apifox）  
> 层级来源：各接口文档 YAML `x-apifox-folder`；分享站无公开 md 时标注「文档暂无」，以 App 实际 path 为准。

## 约定

| 项 | 说明 |
|----|------|
| 业务 Base | `{gateway}/mobile` + `/v1/...` |
| 网关根 | `useGatewayRoot: true` → `{gateway}` + 路径（OAuth：`/auth/oauth2/...`） |
| Apifox OAuth 路径 | 文档多为 `/oauth2/token`、`/oauth2/logout`；App 请求 `/auth/oauth2/*` |
| Apifox | **只读查阅**；对齐实现只改本仓库 |
| 不计入本表 | 路由 `/auth/agreement/*`；融云 SDK；OSS 预签名 PUT；媒体 URLSession 下载；`PaymentService`（无 path） |
| 不写入本表 | App **未调用** 的 Apifox 接口（如 `GET /v1/coupon/getCouponList`）；历史误写 path（如 `getPackageDetail`，已不存在） |

**唯一后端 path 合计：48**（`POST /auth/oauth2/token` 计 1 条）。

---

## 1. 按 Apifox 层级（目录树）

```
登录注册/
├── 用户端app
│   └── POST /auth/oauth2/token          # 短信登录或注册 / 账号密码登录 / 微信 WE_CHAT_APP_LOGIN / Token 刷新
└── DELETE /auth/oauth2/logout

App端/
├── 系统/
│   ├── 系统短信管理
│   │   └── GET  /v1/mobileVerification/sendVerificationCode
│   ├── 用户管理
│   │   ├── POST /v1/users/updateCurrentProfile
│   │   ├── GET  /v1/users/getCurrentUserBaseInfo
│   │   ├── GET  /v1/users/getUserCenterOverview
│   │   ├── GET  /v1/users/getUserCenterHealthManage
│   │   ├── POST /v1/users/resetPasswordByMobile
│   │   ├── POST /v1/users/changeMobile
│   │   ├── POST /v1/users/cancelCurrentUser
│   │   ├── POST /v1/users/changeCurrentPassword
│   │   ├── GET  /v1/users/getWechatBindStatus
│   │   ├── POST /v1/users/bindWechat
│   │   └── POST /v1/users/unbindWechat
│   ├── 字典管理
│   │   └── POST /v1/dictionary/getDictionaryByParentId2
│   └── 阿里云OSS
│       └── GET  /v1/cos/getCosSign
├── 机构/
│   ├── 医院管理
│   │   ├── GET /v1/hospital/searchPage
│   │   └── GET /v1/hospital/getById
│   ├── 医生管理
│   │   └── GET /v1/doctor/getDoctorPage
│   └── 档案管理
│       ├── GET  /v1/archive/getOArchiveByUserId
│       └── POST /v1/archive/saveArchiveHospital
├── 线下履约/
│   └── 康养小屋相关接口
│       ├── GET /v1/cabin/list
│       ├── GET /v1/cabin/detail
│       ├── GET /v1/cabin/categoryList
│       ├── GET /v1/cabin/configList
│       ├── GET /v1/cabin/bookDetail
│       ├── GET /v1/cabin/bookLimitCheck
│       ├── POST /v1/cabin/book
│       ├── GET /v1/cabin/appointments
│       ├── GET /v1/cabin/reservationDetail
│       ├── POST /v1/cabin/confirm
│       ├── POST /v1/cabin/cancel
│       └── GET /v1/cabin/entitlementList
│   └── 服务项目相关接口
│       └── GET /v1/serviceItem/detail
├── 商城/
│   ├── 收货地址管理
│   ├── 购物车管理
│   ├── 商城套餐相关接口
│   ├── 商城订单相关接口
│   │   └── GET /v1/order/getPaymentDiscountAdvice
│   ├── 订单支付服务
│   │   └── POST /v1/orderPay/orderPay
│   ├── 商城退款订单相关接口
│   └── 优惠券领用 / 员工权益卡管理
├── 内容/
│   ├── 展示位内容设置管理
│   │   └── GET /v1/columnContent/getByCode
│   ├── 知识库内容控制层
│   │   ├── GET /v1/content/search
│   │   └── POST /v1/content/share
│   └── 版本管理
│       └── GET /v1/version/getLatestVersionForApp
├── IM/
│   ├── 群组会话
│   │   ├── GET /v1/session/getGroup
│   │   ├── GET /v1/session/getGroupMembers
│   │   └── GET /v1/session/getUserParticipateAllTeam
│   └── IM账户管理
│       ├── GET /v1/account/getRongCloudConfig
│       └── POST /v1/account/addRongImAccount
├── 居家健康/
│   ├── 监测方案定义
│   │   └── GET /v1/scheme/getUserToDayMonitorTask
│   └── 饮食方案
│       └── GET /v1/diningScheme/downloadDietPoster
└── 监测/
    ├── 我的健康页
    │   └── GET  /v1/healthPage/getCmsConfig
    ├── 体征监测卡片
    │   └── GET  /v1/monitorHealth/getMonitorCardList
    ├── 用户监测卡片配置
    │   ├── GET  /v1/userMonitorCardConfig/getUserMonitorCardConfig
    │   └── POST /v1/userMonitorCardConfig/saveUserMonitorCardConfig
    └── 体检报告管理
        ├── GET  /v1/medicalReport/getMedicalReportStatistics
        ├── GET  /v1/medicalReport/getMedicalReportPageList
        ├── GET  /v1/medicalReport/getMedicalReportDetail
        ├── POST /v1/medicalReport/saveOrUpdateMedicalReport
        ├── POST /v1/medicalReport/confirmUploadComplete
        ├── GET  /v1/medicalReport/getInterpretationEligibility
        └── POST /v1/medicalReport/applyInterpretation
会员活动/
└── 用户端
    ├── GET /v1/memberActivity/client/listMyActivitiesForClient
    └── GET /v1/memberActivity/client/getDetailForClient
```

---

## 2. 全量明细表（按层级排序）

### 2.1 登录注册

| # | Method | App 请求 Path | Apifox 层级 | 调用位置 | Apifox（只读） |
|---|--------|---------------|-------------|----------|----------------|
| 1 | POST | `/auth/oauth2/token` | `登录注册/用户端app` | `LoginService`、`OAuthAuthenticator` | [短信登录](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/475979028e0.md) / [密码登录](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/475959250e0.md) |

> `#1` 另支持 `grant_type=WE_CHAT_APP_LOGIN`（微信 App 登录；未绑定手机返回 `AU0001`，绑定再提交 `code`+`mobile`+`smsCode`）。见 `openspec/changes/wechat-app-login/`。
| 2 | DELETE | `/auth/oauth2/logout` | `登录注册` | `LoginService.logout` | [退出登录](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/481379011e0.md) |

> 网关：`useGatewayRoot = true`。Apifox 文档 path 为 `/oauth2/*`。

### 2.2 App端 / 系统

| # | Method | Path | Apifox 层级 | 调用位置 | Apifox（只读） |
|---|--------|------|-------------|----------|----------------|
| 3 | GET | `/v1/mobileVerification/sendVerificationCode` | `App端/系统/系统短信管理` | `LoginService` | [发送验证码](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330856e0.md) |
| 3a | GET | `/v1/mobileVerification/checkedSmsCode` | `App端/系统/系统短信管理` | `LoginService` | 文档暂无 / 以代码 path 为准（Apifox `checkedSmsCode`） |
| 4 | POST | `/v1/users/updateCurrentProfile` | `App端/系统/用户管理` | `UserService` | [修改资料](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/477932114e0.md) |
| 5 | GET | `/v1/users/getCurrentUserBaseInfo` | `App端/系统/用户管理` | `UserService` / `UserManager` | [当前用户](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/478379956e0.md) |
| 5a | GET | `/v1/users/getUserCenterOverview` | `App端/系统/用户管理` | `UserService` / `MyViewModel` | [个人中心概览](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/503199941e0.md) |
| 5b | GET | `/v1/users/getUserCenterHealthManage` | `App端/系统/用户管理` | `UserService` / `MyViewModel` | [个人中心健康管理](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/515137082e0.md) |
| 6 | POST | `/v1/users/resetPasswordByMobile` | `App端/系统/用户管理` | `UserService` | [重置密码](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/476633097e0.md) |
| 7 | POST | `/v1/users/changeMobile` | `App端/系统/用户管理` | `UserService` | [改手机号](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330847e0.md) |
| 8 | POST | `/v1/users/cancelCurrentUser` | `App端/系统/用户管理` | `UserService` | [注销](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/483911256e0.md)；业务码 `O0012` 表示有未完成订单，`data` 为订单 id |
| 9 | POST | `/v1/users/changeCurrentPassword` | `App端/系统/用户管理` | `UserService` | [改当前密码](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/476633098e0.md) |
| 9a | GET | `/v1/users/getWechatBindStatus` | `App端/系统/用户管理` | `UserService` / `SecuritySettingsViewController` / `WechatAuthorizationViewController` | 查询当前用户微信绑定状态（Apifox OAS: `getWechatBindStatus`，响应 `bound: Bool`） |
| 9b | POST | `/v1/users/bindWechat` | `App端/系统/用户管理` | `UserService` / `WechatAuthorizationViewController` | 为当前用户绑定微信账号（Apifox OAS: `bindWechat`，Query `code`） |
| 9c | POST | `/v1/users/unbindWechat` | `App端/系统/用户管理` | `UserService` / `WechatAuthorizationViewController` | 解除当前用户的微信账号绑定（Apifox OAS: `unbindWechat`） |
| 9d | GET | `/v1/users/getMyHeaderList` | `App端/系统/用户管理` | `EquipmentBindService`（设置 / 我的设备） | [我的列表](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/529785604e0.md)。Query `type=2` 为我的设备，按绑定时间倒序，不分组 |
| 10 | POST | `/v1/dictionary/getDictionaryByParentId2` | `App端/系统/字典管理` | `DictionaryService` | [字典](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330853e0.md) |
| 11 | GET | `/v1/cos/getCosSign` | `App端/系统/阿里云OSS` | `OSSManager` | Query：`folderName`、`ext`、`mimeType`。返回的 `signUrl` 按空 `Content-Type` 签名，PUT 不带 `Content-Type`。[OSS 签名](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330939e0.md) |

### 2.3 App端 / 机构

| # | Method | Path | Apifox 层级 | 调用位置 | Apifox（只读） |
|---|--------|------|-------------|----------|----------------|
| 12 | GET | `/v1/hospital/searchPage` | `App端/机构/医院管理` | `HospitalService` | [搜索医院](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/488248475e0.md) |
| 13 | GET | `/v1/hospital/getById` | `App端/机构/医院管理` | `HospitalService` | [医院详情](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330908e0.md) |
| 14 | GET | `/v1/doctor/getDoctorPage` | `App端/机构/医生管理` | `DoctorService` | [医生分页](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330896e0.md) |
| 15 | GET | `/v1/archive/getOArchiveByUserId` | `App端/机构/档案管理` | `UserService` | [默认档案](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/486441727e0.md) |

> `#15` 客户端使用 `data.archiveComplete` 作为 `/onboarding` 唯一门禁；另解码 `sex` / `birthday` 等回填字段。Apifox 分享站 `OArchiveVO` 可能尚未同步这些字段（以联调 JSON 为准）。
| 15b | GET | `/v1/archive/calculateArchiveCompletion` | `App端/机构/档案管理` | `UserService` | 文档暂无（Apifox OAS：`calculateArchiveCompletion`，Query `userId`；响应 `completionPercentage` 0–100） |
| 16 | POST | `/v1/archive/saveArchiveHospital` | `App端/机构/档案管理` | `UserService` | [保存档案机构](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/491046480e0.md) |
| 16b | GET | `/v1/cabin/list` | `App端/线下履约/康养小屋相关接口` | `CabinService`（康养小屋列表） | [机构分页](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/529266269e0.md)。Query：`keyword`、`pageNum`、`pageSize`。定位开启时另传 `longitude`、`latitude`（GCJ-02）；未开启时只传 `province`、`city`、`area`。从我的权益进入时另传 `projectId`；首页金刚区不传 |
| 16c | GET | `/v1/cabin/detail` | `App端/线下履约/康养小屋相关接口` | `CabinService`（门店详情） | [门店详情](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/529266267e0.md)。Query：`hospitalId` |
| 16d | GET | `/v1/cabin/categoryList` | `App端/线下履约/康养小屋相关接口` | `CabinService`（服务分类） | [服务分类](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/529785605e0.md)。Query：`hospitalId` |
| 16e | GET | `/v1/cabin/configList` | `App端/线下履约/康养小屋相关接口` | `CabinService`（分类下项目） | [项目列表](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/529266270e0.md)。Query：`hospitalId`、`parentId`。列表封面用导航图 `navigateUrl`，不用介绍图 `imgUrls` |
| 16f | GET | `/v1/cabin/bookDetail` | `App端/线下履约/康养小屋相关接口` | `CabinService`（项目预约页、我的权益卡片） | [预约页详情](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/529785607e0.md)。Query：`configId`，可选 `date`（`yyyy-MM-dd`）。付费项目返回 `price`。体检和就医协助的权益卡片带上上一页的 `businessType` 打开此页，不展示日期和时段；次数够时底部预约与列表「去预约」相同。小屋卡片进入小屋列表并传 `projectId`。消耗成功后刷新权益列表和本页次数 |
| 16n | GET | `/v1/cabin/bookLimitCheck` | `App端/线下履约/康养小屋相关接口` | `CabinService`（确定预约前） | [预约限流前置校验](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/534863042e0.md)。Query：`configId`、`reserveDate`。`limitType`：0 可预约，1 当日名额已满，2 超每人每日，3 超每人每月。非 0 用 `title`、`msg` 弹窗并停止 |
| 16g | POST | `/v1/cabin/book` | `App端/线下履约/康养小屋相关接口` | `CabinService`（提交预约、权益确认消耗） | [小屋项目预约](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/530062590e0.md)。小屋预约 JSON：`configId`、`reserveDate`、`sourceType`、`startTime`、`endTime`、`quantity`；`sourceType=3` 时另传 `orderId`。`data` 可以是预约单 id，也可以是 `{ id, manualAccess }`。体检和就医协助确认消耗只传 `configId`、`sourceType=2`、`quantity=1`，弹窗使用返回的姓名、电话和二维码 |
| 16m | POST | `/v1/cabin/createReservationOrder` | `App端/线下履约/康养小屋相关接口` | `CabinService`（付费预约创建订单） | Apifox OAS：`createReservationOrder`。JSON 只有 `configId`。`data` 为订单 id。日期和时段不传，支付成功后再调用 `POST /v1/cabin/book` |
| 16h | GET | `/v1/cabin/appointments` | `App端/线下履约/康养小屋相关接口` | `CabinService`（小屋预约记录、首页待服务轮播、预约记录） | [当前登录人的预约记录分页](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/529785606e0.md)。Query：可选 `businessType`（1 小屋 / 2 体检 / 3 就医协助）、`status`（1 待安排 / 2 待确认 / 3 待服务 / 4 服务中 / 5 已完成 / 6 已取消 / 7 已过期，空为全部）、`pageNum`、`pageSize`。小屋列表和首页待服务传 `businessType=1`。我的权益里的预约记录不传 `businessType`，只按 `status`、`pageNum`、`pageSize` 请求一次 |
| 16k | GET | `/v1/cabin/reservationDetail` | `App端/线下履约/康养小屋相关接口` | `CabinService`（预约详情、体检和就医协助使用详情） | [预约详情](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/531651137e0.md)。Query：`id`。返回的 `businessType` 决定详情模板：1 康养小屋，2 体检，3 就医协助。使用详情另读名称、时间、`hospitalName`、`address`、经纬度、`contactName`、`contactPhone`、`description`、`department`、`doctor`，以及完成、取消、过期时间 |
| 16p | POST | `/v1/cabin/confirm` | `App端/线下履约/康养小屋相关接口` | `CabinService`（待确认详情） | 用户确认预约。JSON：`id`。成功后回到预约记录并刷新 |
| 16l | POST | `/v1/cabin/cancel` | `App端/线下履约/康养小屋相关接口` | `CabinService`（取消预约、待服务取消服务） | [取消预约](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/531651134e0.md)。JSON：`id`，可选 `reason`。体检和就医协助待服务详情用同一接口，确认文案说明安排不再保留且消耗本次权益 |
| 16j | GET | `/v1/serviceItem/detail` | `App端/线下履约/服务项目相关接口` | `ServiceItemService`（封装保留，权益卡片不调用） | 后端无此接口。我的权益卡片的项目预约走 `GET /v1/cabin/bookDetail`，Query 为 `configId` |
| 16o | GET | `/v1/cabin/entitlementList` | `App端/线下履约/康养小屋相关接口` | `CabinService`（我的权益） | Apifox OAS：`entitlementList`（我的权益列表）。无 Query。`data` 为数组：`id`（权益 ID）、`projectId`（服务项目 ID，小屋列表筛选）、`configId`（项目配置 ID，预约详情）、`name`、`description`、`imgUrls`、`businessType`（1 小屋 / 2 体检 / 3 就医协助）、`payType`、`sourceType`、`requireManual`、`remainingQuantity`、`availableQuantity`、`manualAccess`（`chineseName` / `mobile` / `qrCode`，仅体检或就医协助且需人工时返回） |

### 2.4 App端 / 商城

| # | Method | Path | Apifox 层级 | 调用位置 | Apifox（只读） |
|---|--------|------|-------------|----------|----------------|
| 17 | GET | `/v1/address/getAddressList` | `App端/商城/收货地址管理` | `AddressService` | [地址列表](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330757e0.md) |
| 18 | POST | `/v1/address/saveOrUpdateAddress` | `App端/商城/收货地址管理` | `AddressService` | [新增修改地址](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330756e0.md) |
| 19 | DELETE | `/v1/address/deleteAddressById` | `App端/商城/收货地址管理` | `AddressService` | [删除地址](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330758e0.md) |
| 20 | POST | `/v1/shoppingCart/saveShoppingCartOrPurchase` | `App端/商城/购物车管理` | `ShoppingCartService` | [加购/购买](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330718e0.md) |
| 21 | GET | `/v1/shoppingCart/getShoppingCartList` | `App端/商城/购物车管理` | `ShoppingCartService` | [购物车列表](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330722e0.md) |
| 22 | DELETE | `/v1/shoppingCart/deleteShoppingCart` | `App端/商城/购物车管理` | `ShoppingCartService` | [删购物车](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330724e0.md) |
| 22a | GET | `/v1/shoppingCart/getShoppingCartCount` | `App端/商城/购物车管理` | `ShoppingCartService` / `ShoppingCartBadgeStore` | 文档暂无（Apifox OAS：`getShoppingCartCount`，`ResultLong.data` 为当前用户购物车数量；以代码 path 为准） |
| 23 | GET | `/v1/hospitalPackage/getEnabledHospitalPackagePage` | `App端/商城/商城套餐相关接口` | `HospitalPackageService` | [启用套包分页](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/484150836e0.md) |
| 23b | GET | `/v1/hospitalPackage/searchEnabledPackagePage` | `App端/商城/商城套餐相关接口` | `HospitalPackageService`（首页搜索：健康服务 / 富德优选） | Query：`keyword`、`type`（1 健康服务 / 2 富德优选）必填；`hospitalId` 仅健康服务传当前机构；`pageNum`、`pageSize` 可选 |
| 24 | GET | `/v1/hospitalPackage/getEnabledRetailHospitalPackagePage` | `App端/商城/商城套餐相关接口` | `HospitalPackageService` | [零售套包分页](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/487882770e0.md) |
| 25 | GET | `/v1/hospitalPackage/getCategoryServiceListByType` | `App端/商城/商城套餐相关接口` | `HospitalPackageService` | [业务类别](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/487882771e0.md) |
| 25a | GET | `/v1/hospitalPackage/getEnabledHospitalPackageListByCategory` | `App端/商城/商城套餐相关接口` | `HospitalPackageService`（选择套餐一次性加载） | 文档暂无（Apifox 层级 `商城/商城套餐相关接口`） |
| 26 | GET | `/v1/hospitalPackage/getHospitalPackageDetail` | `App端/商城/商城套餐相关接口` | `HospitalPackageService` | Query：`hospitalId`、`packageId` 必填；续费可选 `orderId`（返回 `commodityIdList`） |
| 27 | GET | `/v1/order/getAppOrderList` | `App端/商城/商城订单相关接口` | `OrderService`；`renewable=true` 才展示「续费订单」；`offlineFulfillmentFlag=true` 才展示「我的权益」 | [订单列表](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330738e0.md) |
| 28 | GET | `/v1/order/getAppOrderDetail` | `App端/商城/商城订单相关接口` | `OrderService`；`renewable=true` 才展示「续费订单」；`offlineFulfillmentFlag=true` 才展示「我的权益」；明细 `offlineFulfillment` 为 0/1；`canApplyAfterSale` 控制「退款/售后」按钮；`refundReasonType` 控制已完成订单退款原因展示类型（0-不显示，1-退款申请原因，2-退款拒绝原因）；`equipmentFlag=false` 隐藏自提信息、自提地址、物流信息与收货地址 | [订单详情](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330739e0.md) |
| 29 | GET | `/v1/order/getOrderSettlement` | `App端/商城/商城订单相关接口` | `OrderService`；`code=M0104` 套餐内容变化、`code=M0105` 套餐已下架，均走同一提示弹窗（FDAPP-938）；`addressId` 供切换快递地址时回传 `updateOrderDelivery`；`equipmentFlag=false` 隐藏确认订单/待支付的收货方式与自提地址 | [结算信息](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/490169537e0.md) |
| 30 | POST | `/v1/order/insertOrEdit` | `App端/商城/商城订单相关接口` | `OrderService` | [新增编辑订单](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330734e0.md) |
| 31 | POST | `/v1/order/updateOrderDelivery` | `App端/商城/商城订单相关接口` | `OrderService` | [改配送](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/490169536e0.md) |
| 32 | POST | `/v1/order/updateOrderDescription` | `App端/商城/商城订单相关接口` | `OrderService` | [改备注](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/490169535e0.md) |
| 32a | GET | `/v1/order/getPaymentDiscountAdvice` | `App端/商城/商城订单相关接口` | `OrderService`；确认订单点击支付后、`orderPay` 前（FDAPP-1049）。Query `orderId`。`adviceType`：0 直接支付，1/2/3 弹窗确认，其它或接口失败拦住支付 | 文档暂无（Apifox OAS：`getPaymentDiscountAdvice`，支付前券卡确认；以代码 path 为准） |
| 33 | POST | `/v1/orderClearing/submitReturnGoods` | `App端/商城/商城退款订单相关接口` | `OrderService` | [提交退货](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/493050735e0.md) |
| 33a | POST | `/v1/orderPay/orderPay` | `App端/商城/订单支付服务` | `OrderService` / `PaymentService.payMallOrder`；确认订单立即支付；**JSON body** 带回 `amountVersion`、`expectedPayableAmount` | [支付统一接口](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330716e0.md) |
| 34 | GET | `/v1/couponTake/getCouponTakeList` | `App端/商城/优惠券领用` | `CouponService` | [领用列表](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330752e0.md) |
| 35 | POST | `/v1/couponTake/bindCouponTake` | `App端/商城/优惠券领用` | `CouponService` | [绑定优惠券](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330751e0.md) |
| 35a | GET | `/v1/benefitsTake/getCustomerPage` | `App端/商城/员工权益卡管理` | `VoucherService`（卡包列表；`expiringSoon` / `remainDays` 驱动即将到期；`purchaseSubject` 来源，`sourcePartyName` 赠送人，`allowGift` 控制赠送好友，`issuedAt` / `operationNo` 区分员工发放） | [用户卡包分页](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/498029202e0.md) |
| 35b | GET | `/v1/benefitsTake/getCustomerStatusCount` | `App端/商城/员工权益卡管理` | `VoucherService`（角标回退） | [用户状态数量](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/498029201e0.md) |
| 35c | GET | `/v1/benefitsTake/getGiftRecordPage` | `App端/商城/员工权益卡管理` | `VoucherService`（转赠记录；`purchaseSubject` 展示来源） | [转赠记录](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/498029200e0.md) |
| 35d | POST | `/v1/benefitsTake/preCheckByKey` | `App端/商城/员工权益卡管理` | `VoucherService` | [卡密预校验](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/498029194e0.md) |
| 35e | POST | `/v1/benefitsTake/bindByKey` | `App端/商城/员工权益卡管理` | `VoucherService` | [卡密绑定](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/498029199e0.md) |
| 35f | POST | `/v1/benefitsTake/giftBenefit` | `App端/商城/员工权益卡管理` | `VoucherService` | [好友转赠](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/498029198e0.md) |
| 35g | GET | `/v1/benefitsTake/getActivationOverview` | `App端/商城/员工权益卡管理` | `VoucherService`；激活兑换 Hub | [激活兑换入口](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/498627164e0.md) |
| 35h | GET | `/v1/benefitsTake/getRedeemPageInfo` | `App端/商城/员工权益卡管理` | `VoucherService`；兑换套餐页头/分类 | [兑换页基础数据](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/498627161e0.md) |
| 35i | GET | `/v1/benefitsTake/getRedeemPackagePage` | `App端/商城/员工权益卡管理` | `VoucherService`；可兑套餐列表 | [可兑套餐分页](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/498627162e0.md) |
| 35j | GET | `/v1/benefitsTake/getOrderBenefitsList` | `App端/商城/员工权益卡管理` | `VoucherService`；确认订单权益卡 | [订单可选权益卡](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/498627163e0.md) |
| 35k | POST | `/v1/benefitsTake/updateOrderBenefits` | `App端/商城/员工权益卡管理` | `VoucherService`；确认订单绑卡（query） | [保存订单权益卡](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/498627160e0.md) |

### 2.5 App端 / 内容 · IM · 居家健康

| # | Method | Path | Apifox 层级 | 调用位置 | Apifox（只读） |
|---|--------|------|-------------|----------|----------------|
| 36 | GET | `/v1/columnContent/getByCode` | `App端/内容/展示位内容设置管理` | `ColumnContentService` | [栏位内容](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/484052032e0.md) |
| 36a | GET | `/v1/content/search` | `内容/知识库内容控制层` | `ColumnContentService`（首页搜索：健康知识） | Query：`keyword`、`pageNum`、`pageSize`。分页 `list` / `totalCount` / `currPage` / `totalPage`。点击走 `#/content/detail?id=` |
| 36b | POST | `/v1/content/share` | `内容/知识库内容控制层` | `ColumnContentService`（健康知识详情点击分享时立刻调用） | [分享内容](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/529721042e0.md)。Query：`contentId`。不传 Header `payload`。不等微信回调、不等回到 App |
| 36v | GET | `/v1/version/getLatestVersionForApp` | `App端/内容/版本管理` | `AppVersionService` | 文档暂无 / 以代码 path 为准（Apifox OAS `getLatestVersionForApp`） |
| 36a | GET | `/v1/questionnaire/getSchoolExamUserListCount` | `App端/内容/测评问卷` | `QuestionnaireService`（Hub 已改走 `#5b`） | [测评记录数](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/500500978e0.md) |

> `#36v` Query：`type=1`（iOS）、`versionCode`（`CFBundleVersion` 整数）。响应 `data` 可能为空、`CVersion`，或 `{ isUpdate, isForceInstall, version }`。无更新不弹窗；强制更新不可跳过。

> `#36` Query `code`：服务 Hub Banner = `mall_advertisement`；首页 Banner = `home_banner_code`；首页金刚区 = `home_quickLink_code`；首页推荐健康套餐 = `home_healthService_code`；首页健康陪伴 = `home_news_code`。  
> 缓存：`ColumnContentCacheService` — 冷启动预拉已知 code 写入内存；界面优先读缓存，未命中再请求；无 TTL，登出清空。  
> `#36` 响应 `ColumnContentBo.detail`（作者/浏览数/标签等）用于健康陪伴列表展示（Apifox ColumnContentDetailBo）。
| 37 | GET | `/v1/session/getGroup` | `App端/IM/群组会话` | `IMService` | [我的群组](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/478720935e0.md) |

> `#37` 响应 `GroupVO.status`：**仅 `1` 允许用户发送消息**；其它值进入聊天只读。详见 `openspec/specs/im/spec.md`。
| 37a | GET | `/v1/session/getGroupMembers` | `App端/IM/群组会话` | `IMService` | 文档暂无 / 以代码 path 为准（Apifox OAS `getGroupMembers`） |

> `#37a` Query：`groupId`（string，**必填**）；`targetUserId`（int64，可选；全量列表不传）。Header `payload` 不传。**现网 `data` 为成员数组**（`userId` / `userName` / `nickname` / `imageUrl` / `roleName` / `summary`），不是 OAS 的 `GroupMembersVO` 对象。自己展示 `nickname`，空则回退 `userName`。`summary` 非空时在职位下展示，默认 2 行。详见 `openspec/specs/im/spec.md`。
| 38 | GET | `/v1/session/getUserParticipateAllTeam` | `App端/IM/群组会话` | `HomeService` | [参与团队](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/495580451e0.md) |
| 39 | POST | `/v1/account/addRongImAccount` | `App端/IM/IM账户管理` | `RongCloudManager` | [融云账号](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/478384048e0.md) |
| 39a | GET | `/v1/account/getRongCloudConfig` | `App端/IM/IM账户管理` | `RongCloudManager` | Apifox OAS `getRongCloudConfig` |

> `#39a` Bearer，无 query / body。响应 `data.appKey`。进程内只初始化一次；与用户 Token 成对使用。详见 `openspec/specs/im/spec.md`。
| 40 | GET | `/v1/scheme/getUserToDayMonitorTask` | `App端/居家健康/监测方案定义` | `HomeService` | [今日监测任务](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330787e0.md) |
| 41 | GET | `/v1/schemeArchive/getRemainServiceTime` | `居家健康/居家用户信息` | `HomeService` | 文档暂无 / 以代码 path 为准（Apifox OAS `getRemainServiceTime`） |
| 41a | GET | `/v1/diningScheme/downloadDietPoster` | `App端/居家健康` | `DiningSchemeService` | 文档暂无 / 以代码 path 为准（二进制海报；query：`dateTime`、`schemeId`、`bizType`） |

### 2.6 App端 / 监测（健康 Tab）

| # | Method | Path | Apifox 层级 | 调用位置 | Apifox（只读） |
|---|--------|------|-------------|----------|----------------|
| 42 | GET | `/v1/healthPage/getCmsConfig` | `App端/监测/我的健康页` | `HealthPageService` | [健康页 CMS](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/495657301e0.md) |
| 43 | GET | `/v1/monitorHealth/getMonitorCardList` | `App端/监测/体征监测卡片` | `HealthPageService` | [监测卡片列表](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/495657300e0.md) |
| 44 | GET | `/v1/userMonitorCardConfig/getUserMonitorCardConfig` | `App端/监测/用户监测卡片配置` | `HealthPageService` | [查询卡片配置](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/495657299e0.md) |
| 45 | POST | `/v1/userMonitorCardConfig/saveUserMonitorCardConfig` | `App端/监测/用户监测卡片配置` | `HealthPageService` | [保存卡片配置](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/495657298e0.md) |
| 45a | GET | `/v1/medicalReport/getMedicalReportStatistics` | `App端/监测/体检报告管理` | `MedicalReportService`（Hub 已改走 `#5b`） | [体检报告统计](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/495657297e0.md) |
| 45b | GET | `/v1/medicalReport/getMedicalReportPageList` | `监护/体检报告管理` | `MedicalReportService` | Apifox OAS `getMedicalReportPageList` |
| 45c | GET | `/v1/medicalReport/getMedicalReportDetail` | `监护/体检报告管理` | `MedicalReportService` | Apifox OAS `getMedicalReportDetail` |
| 45d | POST | `/v1/medicalReport/saveOrUpdateMedicalReport` | `监护/体检报告管理` | `MedicalReportService` | Apifox OAS `saveOrUpdateMedicalReport` |
| 45e | POST | `/v1/medicalReport/confirmUploadComplete` | `监护/体检报告管理` | `MedicalReportService` | Apifox OAS `confirmUploadComplete` |
| 45f | GET | `/v1/medicalReport/getInterpretationEligibility` | `监测/体检报告管理` | `MedicalReportService` | Apifox OAS `getInterpretationEligibility` |
| 45g | POST | `/v1/medicalReport/applyInterpretation` | `监测/体检报告管理` | `MedicalReportService` | Apifox OAS `applyInterpretation` |

> `#45b`–`#45g` 由体检报告 H5 请求。iOS 不预拉列表。列表不传 `userId`。`applyInterpretation` 的 `reportId` 在 query。是否解锁看 `getUserCenterHealthManage` 的 `accountPoint` 是否有文案，有则先系统人脸 / 指纹 / 锁屏密码，通过后再打开 H5。门禁不与 H5 通信，也没有对应后端接口。详见 `openspec/specs/medical-reports/spec.md`。

### 2.7 App端 / 监测 / 设备绑定（蓝牙流程 BLL 封装）

| # | Method | Path | Apifox 层级 | 调用位置 | Apifox（只读） |
|---|--------|------|-------------|----------|----------------|
| 46 | GET | `/v1/equipmentUser/getEquipmentUserByParam` | `App端/监测/设备绑定` | `EquipmentBindService` | [绑定列表](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/487304345e0.md) |
| 47 | GET | `/v1/equipmentUser/getEquipmentByOne` | `App端/监测/设备绑定` | `EquipmentBindService` | [最近设备](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/503295331e0.md) |
| 48 | POST | `/v1/equipment/getEquipmenByApp` | `App端/监测/设备` | `EquipmentBindService` | [App 设备型号](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/487304342e0.md) |
| 49 | GET | `/v1/equipment/getCompatibleBluetoothList` | `App端/监测/设备` | `EquipmentBindService` | [蓝牙白名单](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/503295335e0.md) |
| 50 | GET | `/v1/equipmentUser/checkEquipmentVaild` | `App端/监测/设备绑定` | `EquipmentBindService` | [库存校验](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/503295332e0.md) |
| 51 | GET | `/v1/equipmentUser/checkEquipmentBind` | `App端/监测/设备绑定` | `EquipmentBindService` | [绑定检查](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/503295333e0.md) |
| 52 | POST | `/v1/equipmentUser/bindEquipment` | `App端/监测/设备绑定` | `EquipmentBindService` | [绑定设备](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/503295330e0.md) |
| 53 | DELETE | `/v1/equipmentUser/deleteEquipmentUserById` | `App端/监测/设备绑定` | `EquipmentBindService` | [解绑](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/503295334e0.md) |
| 54 | GET | `/v1/firmware/getFirmwareUrlByParam` | `App端/监测/设备固件` | `EquipmentBindService` | [固件查询](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/503295336e0.md) |
| 55 | POST | `/v1/monitor/saveOrUpdateMonitorData` | `监护/监测记录` | `EquipmentBindService` | [监测上报](https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/487304328e0.md) |
| 56 | POST | `/v1/monitor/getWeightHomePageData` | `监护/监测记录` | `EquipmentBindService` | 文档暂无 / 以代码 path 为准 |
| 57 | DELETE | `/v1/monitor/delMonitorDataByMonitorId` | `监护/监测记录` | `EquipmentBindService`；体重报告「重新测量」 | 文档暂无 / 以代码 path 为准 |
| 57a | POST | `/v1/monitor/batchSavePlatformHealthData` | `监测/监测记录` | `AppleHealthSyncService` | 文档暂无分享链接 / 以代码 path 为准。批量保存苹果健康的体温、体重、血压、运动、血氧、饮水 |

> 后端蓝牙流程图中新 path（如 `bindEquipmentByApp`、`saveHealthData`）**Apifox 暂无**；以 `EquipmentBindService` 已封装 path 为准。规格：`openspec/changes/weight-h5-scale-ble-status/specs/equipment-bind-api/`。

> 设备大类 Query/Body `type`：`2` 血糖、`3` 体重、`4` 血压、`5` 体温、`6` 血氧（`EquipmentCategoryType`）。

> Query / Body 共用：`hospitalId`（数字串）、`code=column_health`（APP）。保存 Body：`addCardVOList[{cardType, cardName?, sortId}]`，不传 `hiddenCardVOList`。规格见 `openspec/changes/health-page-vitals-cms-api/`。

### 2.8 会员活动 / 用户端

| # | Method | Path | Apifox 层级 | 调用位置 | Apifox（只读） |
|---|--------|------|-------------|----------|----------------|
| 58 | GET | `/v1/memberActivity/client/listMyActivitiesForClient` | `会员活动-用户端` | `MemberActivityService` | 文档暂无分享链接 / 以代码 path 为准。已签到且当天可见，无 query。`detailAccessible` 表示能否进入详情，结束满 2 小时为 false |
| 59 | GET | `/v1/memberActivity/client/getDetailForClient` | `会员活动-用户端` | `MemberActivityService` | 文档暂无分享链接 / 以代码 path 为准。Query `activityId`。检测入口读 `clientDetectionItems`（`description`、`clientDetectionTypeCode` 15/16/17、`pageUrl`、设备图 `imageUrl`/`iconUrl`/`imgUrl`） |

规格：`openspec/specs/my-activities/`。

---

## 3. 按 iOS 模块（BLL/DAL）索引

| 模块文件 | 接口数 | Paths |
|----------|--------|-------|
| `BLL/RegisterLogin/LoginService.swift` | 4 | oauth2/token、oauth2/logout、sendVerificationCode、checkedSmsCode |
| `DAL/Networking/OAuthAuthenticator.swift` | 1（复用） | oauth2/token（refresh） |
| `BLL/User/UserService.swift` | 9 | users/* ×7、archive/* ×2 |
| `BLL/My/AddressService.swift` | 3 | address/* |
| `BLL/My/AppVersionService.swift` | 1 | version/getLatestVersionForApp |
| `BLL/Service/OrderService.swift` | 9 | order/* ×7（含 **getPaymentDiscountAdvice**）、orderClearing/submitReturnGoods、orderPay/orderPay |
| `BLL/Service/ShoppingCartService.swift` | 4 | shoppingCart/* |
| `BLL/Service/CouponService.swift` | 2 | couponTake/* |
| `BLL/My/VoucherService.swift` | 11 | benefitsTake/getCustomerPage、getCustomerStatusCount、getGiftRecordPage、preCheckByKey、bindByKey、giftBenefit、getActivationOverview、getRedeemPageInfo、getRedeemPackagePage、getOrderBenefitsList、updateOrderBenefits |
| `BLL/Service/HospitalPackageService.swift` | 6 | hospitalPackage/*（含 **getHospitalPackageDetail**、**getEnabledHospitalPackageListByCategory**、**searchEnabledPackagePage**） |
| `BLL/Service/HospitalService.swift` | 2 | hospital/* |
| `BLL/Service/DoctorService.swift` | 1 | doctor/getDoctorPage |
| `BLL/Service/ColumnContentService.swift` | 3 | columnContent/getByCode、content/search、content/share |
| `BLL/Service/DictionaryService.swift` | 1 | dictionary/getDictionaryByParentId2 |
| `BLL/Home/HomeService.swift` | 3 | scheme/getUserToDayMonitorTask、session/getUserParticipateAllTeam、schemeArchive/getRemainServiceTime |
| `BLL/Home/MemberActivityService.swift` | 2 | memberActivity/client/listMyActivitiesForClient、memberActivity/client/getDetailForClient |
| `BLL/My/DiningSchemeService.swift` | 1 | diningScheme/downloadDietPoster |
| `BLL/Health/HealthPageService.swift` | 4 | healthPage/getCmsConfig、monitorHealth/getMonitorCardList、userMonitorCardConfig/* ×2 |
| `BLL/Health/EquipmentBindService.swift` | 13 | users/getMyHeaderList、equipmentUser/* ×6、equipment/getEquipmenByApp、equipment/getCompatibleBluetoothList、firmware/getFirmwareUrlByParam、monitor/saveOrUpdateMonitorData、monitor/getWeightHomePageData、monitor/delMonitorDataByMonitorId |
| `BLL/Health/AppleHealthSyncService.swift` | 1 | monitor/batchSavePlatformHealthData |
| `BLL/Message/IMService.swift` | 2 | session/getGroup、session/getGroupMembers |
| `DAL/IM/RongCloudManager.swift` | 2 | account/getRongCloudConfig、account/addRongImAccount |
| `DAL/OSS/OSSManager.swift` | 1 | cos/getCosSign |

---

## 4. 明确排除（勿当作本 App 接口）

| 项 | 说明 |
|----|------|
| `GET /v1/hospitalPackage/getPackageDetail` | **不存在 / 已废弃命名**；正确为 `getHospitalPackageDetail` |
| `POST /v1/users/changePassword` | Apifox 分享站无文档且 App **无调用**，已从 `UserService` 删除 |
| 失效链接 `…/485486161e0` | 分享站 404；已从代码注释与清单移除，**不**在 Apifox 补文档 |
| `GET /v1/coupon/getCouponList` | Apifox 有文档，**本 App 未调用** |
| 订单绑定权益卡 | 确认订单选卡后刷新结算；抵扣金额读 `benefitsAmount`（详情 `couponAmount` 为券抵扣） |
| `/auth/agreement/*` | 协议页路由，非 HTTP API |
| `/v1/monitor/*`（除 `saveOrUpdateMonitorData`、`getWeightHomePageData`、`delMonitorDataByMonitorId`、`batchSavePlatformHealthData`） | 其它体征录入 path 当前工程无 Swift 调用（多走 H5）；**已封装** `saveOrUpdateMonitorData`、`getWeightHomePageData`、`delMonitorDataByMonitorId` → `EquipmentBindService`，`batchSavePlatformHealthData` → `AppleHealthSyncService`；勿与 `/v1/monitorHealth/*` 混淆 |

---

## 5. 校验方法（防漏）

```bash
rg -o --glob '*.swift' '/(v1|auth)/[A-Za-z0-9_./-]+' lhjk-client-new | sort -u
rg -l --glob '*.swift' 'getAsync|getDataAsync|postAsync|deleteAsync|putAsync|postFormURLEncodedAsync|publicPostFormURLEncodedAsync' lhjk-client-new
```

新增接口时：只读 Apifox → 改本仓库 → 更新本清单。
