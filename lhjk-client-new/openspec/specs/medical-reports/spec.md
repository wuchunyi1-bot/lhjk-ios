# 体检报告单

「我的 → 体检报告单」、`/me/medical-reports` 以及 `/medical-reports` 别名打开 H5。列表、详情、上传、人工解读都在这一个 WebView 里完成。iOS 不请求报告列表，也不绘制这些页面。

H5 地址由 `H5Config` 拼接 `token`、`platform=ios`、`senior`、`versionCode`。没有报告 id 时不拼假 `reportId`。

| 原生路由 | H5 | 标题 | 额外 Query |
| --- | --- | --- | --- |
| `/me/medical-reports`、`/medical-reports` | `#/medical-reports` | 体检报告单 | — |
| `…/upload` | `#/medical-reports/upload` | 上传体检报告 | 路由里有 `reportId` 或 `id` 时带上 `reportId` |
| `…/detail` | `#/medical-reports/detail` | 报告详情 | 有 id 时带 `reportId`。`tab=result` 时再带 `tab=result`，供 H5 打开「人工解读」 |

## 门禁

进入列表、上传或详情时，先请求 `GET /v1/users/getUserCenterHealthManage`。用返回的 `accountPoint`（体检报告数量文案）判断有没有报告。文案为空，或开头数量是 `0`（如 `0`、`0份`、`0 份已上传`），视为没有报告。`1 份已上传`、`2` 视为有报告。不以数字开头的文案（如「暂无」）仍视为有报告。这次判断不请求报告列表，也不与 H5 通信。网页在结论出来之前不加载。

详情和上传从外面直接打开时也按同一份文案判断，不因为地址上有 `reportId` 就直接当有报告。

### Requirement: 还不知道有没有报告时不解锁

#### Scenario: 个人中心请求失败

- **WHEN** `getUserCenterHealthManage` 失败
- **THEN** 不加载 H5，也不弹授权、不调系统解锁
- **AND** 提示失败文案，可重试或返回

### Requirement: 没有报告时不解锁

#### Scenario: 文案为空或数量为 0

- **WHEN** `accountPoint` 为空，或开头数量是 `0`（含 `0 份已上传`）
- **THEN** 不弹授权，也不调系统解锁
- **AND** 记本次流程已解锁，然后加载 H5
- **AND** 这次停留里可以上传；回到「我的」之后，如果已经有报告，再次进入才需要解锁

### Requirement: 有报告时先授权，再每次从「我的」进入都解锁

授权按当前登录用户记在本机。允许之后不再弹出授权。本次解锁只在报告流程内有效，回到「我的」即失效。人脸、指纹和锁屏密码使用系统 `LAContext.evaluatePolicy(.deviceOwnerAuthentication)`。手机没有人脸、指纹，也没有锁屏密码时，系统无法核验本人，直接打开，不弹授权，也不提示去系统设置。App 不绘制人脸按钮、指纹按钮或 6 位密码盘，也不把验证结果上传。

`Info.plist` 需要 `NSFaceIDUsageDescription`（建议文案：用于验证您的身份后查看体检报告）。没有这项时，面容验证无法调起。

#### Scenario: 首次有报告

- **WHEN** `accountPoint` 表示已有报告，且当前账号还没有允许过
- **THEN** 先弹出「授权系统密码」，此时不加载 H5
- **AND** 不允许则回到「我的」，不记授权
- **AND** 允许后记在本机，并立刻调系统解锁

#### Scenario: 已经允许过

- **WHEN** 再次从「我的」进入，`accountPoint` 仍表示已有报告，且本次流程尚未解锁
- **THEN** 不再弹授权，直接调系统解锁，此时不加载 H5

#### Scenario: 解锁结果

- **WHEN** 系统验证通过
- **THEN** 记本次解锁，再加载 H5
- **AND** 随后在这个 WebView 里进入详情、上传，不再验证
- **WHEN** 用户取消或验证失败
- **THEN** 不加载 H5，关闭页面回到「我的」
- **WHEN** 手机没有设置人脸、指纹或锁屏密码（`canEvaluatePolicy(.deviceOwnerAuthentication)` 为否，或验证结果为不可用）
- **THEN** 不弹授权，不调系统解锁，也不提示去系统设置
- **AND** 记本次流程已解锁，然后加载 H5

#### Scenario: 这次流程里已经解锁

- **WHEN** 本次流程已经解锁后再进入列表、上传或详情
- **THEN** 直接加载 H5，不再请求个人中心，也不再弹授权或调系统解锁

## H5 页面

列表、详情、上传和人工解读由 H5 请求对应接口并展示。iOS 不替这些页面预拉 `getMedicalReportPageList`。

列表展示报告名称、体检机构、体检或上传日期、状态。异常数只在解析完成、待解读、已解读时展示。

| status | 展示 | 操作 |
| --- | --- | --- |
| 0 | 未上传完成 | 继续上传 |
| 1 | 正在解析 | 可进详情，详情不展示指标 |
| 2 | 解析完成 | 查看报告 |
| 3 | 待解读 | 查看报告 |
| 4 | 已解读 | 查看报告 |
| 5 | 解析失败，文案用 `extractErrorMessage` | 重新上传 |

详情里异常指标在前，正常指标在后。待复核指标不展示，也不计入检查项和异常数。「AI解读」展示 `aiInterpret`，并保留页底说明：本内容由人工智能生成，不能作为诊断或治疗依据。状态为 4 时增加「人工解读」，展示 `manualInterpret`。

原件里的图片由 H5 自己预览。`pdf`、`doc`、`docx`、`xls`、`xlsx`、`ppt`、`pptx` 走 `FundeBridge` `previewDocument`，宿主下载后用 Quick Look 打开，不附带登录 token。

上传由 H5 完成。拍照前可走 `requestCameraPermission`；选图和选文件仍由 H5 完成，App 不回传文件。继续上传沿用路由里的 `reportId`。

### Requirement: 人工解读资格

点「人工解读」先请求 `GET /v1/medicalReport/getInterpretationEligibility`。

#### Scenario: 没有服务管理群

- **WHEN** `state` 为 1
- **THEN** 标题「请先购买健康管理服务」，正文「您还没有服务管理群。购买健康管理服务后，即可申请人工解读。」
- **AND** 按钮为「我知道了」和「去购买」，去购买进入服务列表

#### Scenario: 次数用完

- **WHEN** `state` 为 2
- **THEN** 标题「权益次数已用完」，正文「当前人工解读权益次数已用完，暂时无法继续申请。」
- **AND** 只有「我知道了」，不发起申请

#### Scenario: 可以申请

- **WHEN** `state` 为 3
- **THEN** 标题「扣除权益次数」，正文写入报告名称和 `remainingQuantity`
- **AND** 按钮为「取消」和「确认扣除」
- **AND** 确认后 `POST /v1/medicalReport/applyInterpretation?reportId=`，成功后刷新详情
