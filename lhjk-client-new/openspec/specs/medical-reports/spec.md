# 体检报告单

「我的 → 体检报告单」以及 `/medical-reports` 别名打开原生页面。列表、详情、上传不再进入 H5。

## 解锁

人脸、指纹和锁屏密码使用系统 `LAContext.evaluatePolicy(.deviceOwnerAuthentication)`。App 不绘制人脸按钮、指纹按钮或 6 位密码盘，也不把验证结果上传。

`Info.plist` 需要 `NSFaceIDUsageDescription`（建议文案：用于验证您的身份后查看体检报告）。没有这项时，面容验证无法调起。

### Requirement: 没有报告时不解锁

进入列表后先请求 `GET /v1/medicalReport/getMedicalReportPageList`，请求完成前不展示报告内容。

#### Scenario: 列表为空

- **WHEN** 第一页没有报告
- **THEN** 直接展示空态「暂无体检报告，可将体检报告拍照上传」和上传入口
- **AND** 不弹出授权，也不调系统解锁
- **AND** 这次停留在报告流程内可以上传；回到「我的」之后，如果已经有报告，再次进入才需要解锁

#### Scenario: 列表请求失败

- **WHEN** 还不知道有没有报告时请求失败
- **THEN** 不展示报告，也不弹解锁
- **AND** 提示失败文案，可重试或返回

### Requirement: 有报告时先授权，再每次从「我的」进入都解锁

授权按当前登录用户记在本机。允许之后不再弹出授权。本次解锁只在报告流程内有效，回到「我的」即失效。

#### Scenario: 首次有报告

- **WHEN** 列表至少有一条报告，且当前账号还没有允许过
- **THEN** 弹出「授权系统密码」
- **AND** 不允许则回到「我的」，不记授权
- **AND** 允许后记在本机，并立刻调系统解锁

#### Scenario: 已经允许过

- **WHEN** 再次从「我的」进入，且仍有报告
- **THEN** 不再弹授权，直接调系统解锁

#### Scenario: 解锁结果

- **WHEN** 系统验证通过
- **THEN** 展示列表；随后进入详情、上传、原件预览都不再验证
- **WHEN** 用户取消、验证失败，或手机没有锁屏密码
- **THEN** 不展示报告，回到「我的」

#### Scenario: 从详情入口进入

- **WHEN** 会话或其他入口直接打开 `/me/medical-reports/detail`，且当前流程尚未解锁
- **THEN** 先按同样规则授权和系统解锁，通过后再请求详情
- **AND** 参数 `tab=result` 且报告状态为已解读时，打开「人工解读」页签

## 列表

`GET /v1/medicalReport/getMedicalReportPageList`，只传 `pageNum`、`pageSize`。不传 `userId`。顺序使用接口返回顺序。

卡片展示报告名称、体检机构、体检或上传日期、状态。异常数只在解析完成、待解读、已解读时展示。

| status | 展示 | 操作 |
| --- | --- | --- |
| 0 | 未上传完成 | 继续上传 |
| 1 | 正在解析 | 可进详情，详情不展示指标 |
| 2 | 解析完成 | 查看报告 |
| 3 | 待解读 | 查看报告 |
| 4 | 已解读 | 查看报告 |
| 5 | 解析失败，文案用 `extractErrorMessage` | 重新上传 |

列表字段文档未写状态 5。接口若返回 5，按解析失败展示。

## 详情

`GET /v1/medicalReport/getMedicalReportDetail?id=`。

- 异常指标在前，正常指标在后。待复核指标不展示，也不计入检查项和异常数。
- 「AI解读」展示 `aiInterpret`。页底红色小字：本内容由人工智能生成，不能作为诊断或治疗依据。
- 状态为 4 时增加「人工解读」，展示 `manualInterpret`。
- 原件使用 `fileList`。图片在 App 内查看。其他文件下载后用 Quick Look 打开，不附带登录 token。

### Requirement: 人工解读资格

点「人工解读」先请求 `GET /v1/medicalReport/getInterpretationEligibility`。

#### Scenario: 没有服务管理群

- **WHEN** `state` 为 1
- **THEN** 标题「请先购买健康管理服务」，正文「您还没有服务管理群。购买健康管理服务后，即可申请人工解读。」
- **AND** 按钮为「我知道了」和「去购买」，去购买进入 `/services`

#### Scenario: 次数用完

- **WHEN** `state` 为 2
- **THEN** 标题「权益次数已用完」，正文「当前人工解读权益次数已用完，暂时无法继续申请。」
- **AND** 只有「我知道了」，不发起申请

#### Scenario: 可以申请

- **WHEN** `state` 为 3
- **THEN** 标题「扣除权益次数」，正文写入报告名称和 `remainingQuantity`
- **AND** 按钮为「取消」和「确认扣除」
- **AND** 确认后 `POST /v1/medicalReport/applyInterpretation?reportId=`，成功后刷新详情

## 上传

拍照、相册图片，或 PDF / Word。文件先经现有 OSS 上传到 `common`，再 `POST /v1/medicalReport/saveOrUpdateMedicalReport` 提交 `fileName`、`fileUrl`、`fileSize`、`fileSuffix`。继续上传和重新上传带原报告 `id`。保存成功后 `POST /v1/medicalReport/confirmUploadComplete`，再回到列表。

没有草稿时不能确认。原型中的每天 5 份、每周 5 份本地计数不实现；服务端拒绝时展示返回文案。原型中的「注销演示」不实现。
