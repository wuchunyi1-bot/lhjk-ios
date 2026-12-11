import Foundation

// MARK: - 订单详情 DTO
// Apifox: GET /v1/order/getAppOrderDetail
// https://s.apifox.cn/e82b600d-da6a-4580-88cb-5f0660f85f9b/472330739e0.md

/// 订单详情 `AppOrderDetailBO`
struct AppOrderDetailBO: Decodable {
    let id: Int64?
    let orderName: String?
    let status: Int?
    let payable: Double?
    let price: Double?
    let paymentType: Int?
    let paymentNo: String?
    let createTime: String?
    /// 支付时间
    let payTime: String?
    let hospitalName: String?
    let doctorName: String?
    let packageDescription: String?
    /// 套餐名下方副标题。后端补齐前可能缺失，空则不展示。
    let introduction: String?
    let packageType: Int?
    let packageImageUrl: String?
    let typeOrder: Int?
    let address: String?
    let receiver: String?
    let phone: String?
    let expressAmount: Double?
    /// 优惠券实际抵扣金额
    let couponAmount: Double?
    /// 权益卡实际抵扣总额
    let benefitsAmount: Double?
    let description: String?
    let logisticsNumber: String?
    let logisticsVendor: String?
    let logisticsChineseName: String?
    let shipmentTime: String?
    let beginTime: String?
    let endTime: String?
    let serviceTime: String?
    let shoppingCartPackageDetailList: [OrderDetailPackageLineBO]?
    let refundId: Int64?
    let refundReasons: String?
    let refuseReasons: String?
    let refundApplyTime: String?
    let applyRefund: Double?
    let refundApplyChannel: String?
    let packageId: String?
    let hospitalId: String?
    let categoryServiceId: String?
    /// 1 允许续租，0 不允许（`AppOrderDetailBO.renewed`）。不参与续费按钮展示。
    let renewed: Int?
    /// 是否展示「续费订单」（`AppOrderDetailBO.renewable`）
    let renewable: Bool?
    /// 线下履约套餐。为 true 时详情展示「我的权益」
    let offlineFulfillmentFlag: Bool?
    let parentId: Int64?
    /// 是否可去退货（与列表字段对齐；详情可能暂未下发）
    let canReturnGoods: Bool?
    /// 是否展示「退款/售后」（`AppOrderDetailBO.canApplyAfterSale`）
    let canApplyAfterSale: Bool?
    /// 结算版本，支付时原样带回；缺省可读 `settlementVersion`
    let amountVersion: Int?
    /// 期望应付金额，支付时原样带回
    let expectedPayableAmount: Double?
    /// 换券/换卡/改运费后递增（与 `amountVersion` 同契约时作缺省）
    let settlementVersion: Int?
    /// 订单应付（套包+运费-券-权益）
    let settlementAmount: Double?
    /// 是否包含设备类或零售类实物。`false` 时详情不展示自提/收货履约信息
    let equipmentFlag: Bool?

    /// 退款原因展示类型：0-不显示，1-显示退款申请原因，2-显示退款拒绝原因；其他订单状态返回0
    let refundReasonType: Int?

    private enum CodingKeys: String, CodingKey {
        case id, parentId, orderName, status, payable, price, paymentType, paymentNo, createTime, payTime
        case hospitalName, doctorName, packageDescription, introduction, packageType, packageImageUrl
        case typeOrder, address, receiver, phone, expressAmount, couponAmount, benefitsAmount
        case description, logisticsNumber, logisticsVendor, logisticsChineseName
        case shipmentTime, beginTime, endTime, serviceTime
        case shoppingCartPackageDetailList
        case refundId, refundReasons, refuseReasons, refundApplyTime, applyRefund, refundApplyChannel
        case packageId, hospitalId, categoryServiceId, renewed, renewable, offlineFulfillmentFlag
        case canReturnGoods, canApplyAfterSale
        case amountVersion, expectedPayableAmount, settlementVersion, settlementAmount
        case refundReasonType, equipmentFlag
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = Self.decodeFlexibleInt64(c, key: .id)
        orderName = try c.decodeIfPresent(String.self, forKey: .orderName)
        status = Self.decodeFlexibleInt(c, key: .status)
        payable = Self.decodeFlexibleDouble(c, key: .payable)
        price = Self.decodeFlexibleDouble(c, key: .price)
        paymentType = Self.decodeFlexibleInt(c, key: .paymentType)
        paymentNo = try c.decodeIfPresent(String.self, forKey: .paymentNo)
        createTime = try c.decodeIfPresent(String.self, forKey: .createTime)
        payTime = try c.decodeIfPresent(String.self, forKey: .payTime)
        hospitalName = try c.decodeIfPresent(String.self, forKey: .hospitalName)
        doctorName = try c.decodeIfPresent(String.self, forKey: .doctorName)
        packageDescription = try c.decodeIfPresent(String.self, forKey: .packageDescription)
        introduction = try c.decodeIfPresent(String.self, forKey: .introduction)
        packageType = Self.decodeFlexibleInt(c, key: .packageType)
        packageImageUrl = try c.decodeIfPresent(String.self, forKey: .packageImageUrl)
        typeOrder = Self.decodeFlexibleInt(c, key: .typeOrder)
        address = try c.decodeIfPresent(String.self, forKey: .address)
        receiver = try c.decodeIfPresent(String.self, forKey: .receiver)
        phone = try c.decodeIfPresent(String.self, forKey: .phone)
        expressAmount = Self.decodeFlexibleDouble(c, key: .expressAmount)
        couponAmount = Self.decodeFlexibleDouble(c, key: .couponAmount)
        benefitsAmount = Self.decodeFlexibleDouble(c, key: .benefitsAmount)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        logisticsNumber = try c.decodeIfPresent(String.self, forKey: .logisticsNumber)
        logisticsVendor = try c.decodeIfPresent(String.self, forKey: .logisticsVendor)
        logisticsChineseName = try c.decodeIfPresent(String.self, forKey: .logisticsChineseName)
        shipmentTime = try c.decodeIfPresent(String.self, forKey: .shipmentTime)
        beginTime = try c.decodeIfPresent(String.self, forKey: .beginTime)
        endTime = try c.decodeIfPresent(String.self, forKey: .endTime)
        serviceTime = try c.decodeIfPresent(String.self, forKey: .serviceTime)
        shoppingCartPackageDetailList = Self.decodePackageLines(c, key: .shoppingCartPackageDetailList)
        refundId = Self.decodeFlexibleInt64(c, key: .refundId)
        refundReasons = try c.decodeIfPresent(String.self, forKey: .refundReasons)
        refuseReasons = try c.decodeIfPresent(String.self, forKey: .refuseReasons)
        refundApplyTime = try c.decodeIfPresent(String.self, forKey: .refundApplyTime)
        applyRefund = Self.decodeFlexibleDouble(c, key: .applyRefund)
        refundApplyChannel = try c.decodeIfPresent(String.self, forKey: .refundApplyChannel)
        packageId = HospitalPackageID.decodeOptional(c, key: .packageId)
        hospitalId = HospitalPackageID.decodeOptional(c, key: .hospitalId)
        categoryServiceId = HospitalPackageID.decodeOptional(c, key: .categoryServiceId)
        renewed = Self.decodeFlexibleInt(c, key: .renewed)
        renewable = Self.decodeFlexibleBool(c, key: .renewable)
        offlineFulfillmentFlag = Self.decodeFlexibleBool(c, key: .offlineFulfillmentFlag)
        parentId = Self.decodeFlexibleInt64(c, key: .parentId)
        canReturnGoods = Self.decodeFlexibleBool(c, key: .canReturnGoods)
        canApplyAfterSale = Self.decodeFlexibleBool(c, key: .canApplyAfterSale)
        amountVersion = Self.decodeFlexibleInt(c, key: .amountVersion)
        expectedPayableAmount = Self.decodeFlexibleDouble(c, key: .expectedPayableAmount)
        settlementVersion = Self.decodeFlexibleInt(c, key: .settlementVersion)
        settlementAmount = Self.decodeFlexibleDouble(c, key: .settlementAmount)
        refundReasonType = Self.decodeFlexibleInt(c, key: .refundReasonType)
        equipmentFlag = Self.decodeFlexibleBool(c, key: .equipmentFlag)
    }

    /// 套餐含设备类或零售类实物。字段缺省时按含实物处理。
    var containsPhysicalGoods: Bool { equipmentFlag != false }

    var resolvedPackageId: String? {
        guard let raw = packageId?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        return raw
    }

    /// 是否展示「续费订单」：只认 `renewable`
    var canShowRenewAction: Bool {
        AppOrderRenewalRules.canShowRenew(renewable: renewable)
    }

    /// 是否展示「我的权益」：只认 `offlineFulfillmentFlag`
    var canShowBenefitsAction: Bool {
        offlineFulfillmentFlag == true
    }

    /// 是否已发生退款（完成后隐藏再次申请）
    var hasRefundHistory: Bool {
        if let refundId, refundId > 0 { return true }
        if let applyRefund, applyRefund > 0, orderStatus == .completed { return true }
        return false
    }

    /// 是否展示「退款/售后」：只认后端 `canApplyAfterSale`，不做套餐类型/退款历史判断
    var canShowAfterSaleAction: Bool {
        canApplyAfterSale == true
    }

    /// 是否展示「去退货」
    var canShowReturnGoodsAction: Bool {
        AppOrderReturnGoodsRules.canShowForDetail(
            status: orderStatus,
            canReturnGoods: canReturnGoods,
            refundId: refundId
        )
    }

    var orderStatus: AppOrderStatus? {
        guard let status else { return nil }
        return AppOrderStatus(rawValue: status)
    }

    var isExpressDelivery: Bool { typeOrder == 1 }

    var displayInstitutionName: String {
        let name = hospitalName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? "服务机构" : name
    }

    var fulfillmentTitle: String {
        isExpressDelivery ? "收货信息" : "自提信息"
    }

    /// 状态区主文案（驳回时仍展示原主状态）
    var statusTitle: String {
        orderStatus?.label ?? "订单详情"
    }

    var paymentStatusText: String {
        switch orderStatus {
        case .pendingPayment: return "待支付"
        case .cancelled: return "已取消"
        case .none: return "—"
        default: return "已支付"
        }
    }

    var statusHint: String {
        if let reject = noticeBannerText { return reject }
        switch orderStatus {
        case .pendingShip: return "商家备货中，请耐心等待"
        case .pendingReceive: return "商品已发货，请注意查收"
        case .inProgress: return "服务进行中，如有疑问请联系机构"
        case .completed: return "订单已完成，感谢您的信任"
        case .refundReview: return "退款申请审核中，请耐心等待"
        case .refund: return "退款处理中，请耐心等待"
        case .overdue: return "订单已逾期，可联系机构续费或结算"
        case .cancelled: return "订单已取消"
        case .pendingPayment: return "请尽快完成支付"
        case .none: return ""
        }
    }

    var paymentTypeLabel: String {
        DictionaryCacheService.shared.label(parent: .paymentMethod, intValue: paymentType) ?? "—"
    }

    var packageAmount: Double {
        let itemTotal = (shoppingCartPackageDetailList ?? []).reduce(0) { $0 + max(0, $1.price ?? 0) }
        if itemTotal > 0 { return itemTotal }
        // `payable` = 套包金额（不含优惠券、权益卡和运费）
        if let payable { return max(0, payable) }
        return max(0, (price ?? 0) + couponDiscount + benefitDiscount - expressFee)
    }

    var paidAmount: Double {
        if let v = settlementAmount { return max(0, v) }
        if let v = price { return max(0, v) }
        return max(0, packageAmount + expressFee - couponDiscount - benefitDiscount)
    }

    /// 支付提交用结算版本
    var payAmountVersion: Int? { amountVersion ?? settlementVersion }

    /// 支付提交用期望应付
    var payExpectedPayableAmount: Double? {
        if let v = expectedPayableAmount { return max(0, v) }
        if let v = settlementAmount { return max(0, v) }
        return nil
    }

    var expressFee: Double { max(0, expressAmount ?? 0) }
    var couponDiscount: Double { max(0, couponAmount ?? 0) }
    var benefitDiscount: Double { max(0, benefitsAmount ?? 0) }

    var logisticsSummary: String? {
        let number = logisticsNumber?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !number.isEmpty else { return nil }
        let vendor = logisticsChineseName?.nilIfEmpty
            ?? logisticsVendor?.nilIfEmpty
            ?? "物流"
        return "\(vendor)：\(number)"
    }

    var remarkText: String? {
        description?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    var detailLines: [OrderDetailPackageLineBO] {
        shoppingCartPackageDetailList ?? []
    }

    /// 需展示物流/自提信息的商品行（`shipmentStatus` 有值）
    var logisticsLines: [OrderDetailPackageLineBO] {
        detailLines.filter { $0.shipmentStatus != nil }
    }

    // MARK: - 详情区块可见性（对齐 funde PaidOrderDetailView）

    var showsDeliveryAddressCard: Bool {
        guard containsPhysicalGoods, isExpressDelivery else { return false }
        return hasNonEmpty(receiver) || hasNonEmpty(phone) || hasNonEmpty(address)
    }

    var showsInstitutionCard: Bool {
        containsPhysicalGoods && !isExpressDelivery
    }

    var showsExpressLogisticsCard: Bool {
        containsPhysicalGoods && isExpressDelivery
    }

    var showsPickupLogisticsCard: Bool {
        containsPhysicalGoods && !isExpressDelivery
    }

    var institutionCardTitle: String {
        isExpressDelivery ? "服务机构" : "自提地址"
    }

    var institutionAddressText: String {
        let addr = address?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !addr.isEmpty { return addr }
        return "机构地址待补充"
    }

    var contactPhone: String? {
        phone?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    private func hasNonEmpty(_ text: String?) -> Bool {
        !(text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
    }

    // MARK: - 售后

    var isInAfterSaleFlow: Bool {
        switch orderStatus {
        case .refund, .refundReview: return true
        default: return false
        }
    }

    var showsAfterSaleInfoCard: Bool {
        if refuseReasons?.nilIfEmpty != nil, !isInAfterSaleFlow {
            return false
        }
        if isInAfterSaleFlow { return true }
        return refundApplyTime?.nilIfEmpty != nil
            || refundReasons?.nilIfEmpty != nil
            || refundId != nil
            || (applyRefund ?? 0) > 0
    }

    /// 售后信息卡标题：审核中用「退款审核信息」，退款/售后用「退款/售后信息」
    var afterSaleInfoCardTitle: String {
        orderStatus == .refundReview ? "退款审核信息" : "退款/售后信息"
    }

    /// 已完成订单退款原因展示类型：0-不显示，1-显示退款申请原因，2-显示退款拒绝原因；其他订单状态返回0
    /// 兼容老数据或未下发 refundReasonType：若 refuseReasons 有值且非售后流程，仍展示拒绝退款原因
    var resolvedRefundReasonInfo: (title: String, content: String)? {
        if let type = refundReasonType {
            switch type {
            case 1:
                if let reason = refundReasons?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
                    return ("申请退款原因", reason)
                }
            case 2:
                if let reason = refuseReasons?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty {
                    return ("拒绝退款原因", reason)
                }
            default:
                return nil
            }
        }
        // 兜底逻辑：未下发 refundReasonType（或为 nil）时，维持旧逻辑
        if let reject = refuseReasons?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
           !isInAfterSaleFlow {
            return ("拒绝退款原因", reject)
        }
        return nil
    }

    /// 特色通知条（顶部状态横幅下方）：当订单有拒绝退款原因时展示（如逾期订单拒绝退款通知）
    var noticeBannerText: String? {
        guard let reject = refuseReasons?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
              !isInAfterSaleFlow else {
            return nil
        }
        return "拒绝退款：\(reject)"
    }

    var refundNoText: String? {
        guard let refundId, refundId > 0 else { return nil }
        return String(refundId)
    }

    var refundReasonText: String? {
        refundReasons?.nilIfEmpty
    }

    var refundApplyTimeText: String? {
        refundApplyTime?.nilIfEmpty
    }

    var refundApplyChannelText: String? {
        refundApplyChannel?.nilIfEmpty
    }

    var refundAmountValue: Double? {
        guard let applyRefund, applyRefund > 0 else { return nil }
        return applyRefund
    }

    private static func decodePackageLines<K: CodingKey>(
        _ container: KeyedDecodingContainer<K>,
        key: K
    ) -> [OrderDetailPackageLineBO]? {
        guard var array = try? container.nestedUnkeyedContainer(forKey: key) else { return nil }
        var lines: [OrderDetailPackageLineBO] = []
        while !array.isAtEnd {
            if let line = try? array.decode(OrderDetailPackageLineBO.self) {
                lines.append(line)
            } else {
                _ = try? array.decode(FlexibleJSONValue.self)
            }
        }
        return lines.isEmpty ? nil : lines
    }

    private static func decodeFlexibleInt<K: CodingKey>(
        _ container: KeyedDecodingContainer<K>,
        key: K
    ) -> Int? {
        if let v = try? container.decodeIfPresent(Int.self, forKey: key) { return v }
        if let v = try? container.decodeIfPresent(Int64.self, forKey: key) { return Int(v) }
        if let s = try? container.decodeIfPresent(String.self, forKey: key) {
            return Int(s.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    private static func decodeFlexibleInt64<K: CodingKey>(
        _ container: KeyedDecodingContainer<K>,
        key: K
    ) -> Int64? {
        if let v = try? container.decodeIfPresent(Int64.self, forKey: key) { return v }
        if let v = try? container.decodeIfPresent(Int.self, forKey: key) { return Int64(v) }
        if let s = try? container.decodeIfPresent(String.self, forKey: key) {
            return Int64(s.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    private static func decodeFlexibleDouble<K: CodingKey>(
        _ container: KeyedDecodingContainer<K>,
        key: K
    ) -> Double? {
        if let v = try? container.decodeIfPresent(Double.self, forKey: key) { return v }
        if let v = try? container.decodeIfPresent(Int.self, forKey: key) { return Double(v) }
        if let s = try? container.decodeIfPresent(String.self, forKey: key) {
            return Double(s.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    private static func decodeFlexibleBool<K: CodingKey>(
        _ container: KeyedDecodingContainer<K>,
        key: K
    ) -> Bool? {
        if let v = try? container.decodeIfPresent(Bool.self, forKey: key) { return v }
        if let i = try? container.decodeIfPresent(Int.self, forKey: key) { return i != 0 }
        if let s = try? container.decodeIfPresent(String.self, forKey: key) {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if t == "true" || t == "1" { return true }
            if t == "false" || t == "0" { return false }
        }
        return nil
    }
}

/// 订单商品明细 `ShoppingCartPackageDetailBO`
struct OrderDetailPackageLineBO: Decodable {
    /// `shoppingCartPackageDetailList[].id`，物流轨迹 H5 的 `shoppingCartId`
    let id: String?
    let packageName: String?
    let commodityName: String?
    let quantity: Int?
    let billingType: Int?
    let price: Double?
    /// 发货状态：1 待履约；2 已履约（快递=待发货/已发货，自提=待自提/已自提）
    let shipmentStatus: Int?
    /// 预计发货/备货时间
    let presetDeliveryTime: String?
    /// 租售标识：1 租 / 2 售（仅出租展示标记）
    let saleFlag: Int?
    /// 是否线下履约商品：1 是，0 否
    let offlineFulfillment: Int?
    /// 本行物流单号。同一订单里各商品可以不同。
    let logisticsNumber: String?
    /// 本行物流公司编码，如 `shunfeng`、`shentong`。
    let logisticsVendor: String?

    private enum CodingKeys: String, CodingKey {
        case id, packageName, commodityName, quantity, billingType, price
        case shipmentStatus, presetDeliveryTime, saleFlag, offlineFulfillment
        case logisticsNumber, logisticsVendor
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = Self.decodeFlexibleID(c, key: .id)
        packageName = try c.decodeIfPresent(String.self, forKey: .packageName)
        commodityName = try c.decodeIfPresent(String.self, forKey: .commodityName)
        quantity = Self.decodeFlexibleInt(c, key: .quantity)
        billingType = Self.decodeFlexibleInt(c, key: .billingType)
        price = Self.decodeFlexibleDouble(c, key: .price)
        shipmentStatus = Self.decodeFlexibleInt(c, key: .shipmentStatus)
        presetDeliveryTime = try c.decodeIfPresent(String.self, forKey: .presetDeliveryTime)
        saleFlag = Self.decodeFlexibleInt(c, key: .saleFlag)
        offlineFulfillment = Self.decodeFlexibleInt(c, key: .offlineFulfillment)
        logisticsNumber = try c.decodeIfPresent(String.self, forKey: .logisticsNumber)
        logisticsVendor = try c.decodeIfPresent(String.self, forKey: .logisticsVendor)
    }

    /// `saleFlag == 1` 出租；出售及其它值不展示标记
    var showsRentBadge: Bool { PackageSaleFlag.showsRentBadge(saleFlag) }

    var displayName: String {
        let commodity = commodityName?.nilIfEmpty
        let package = packageName?.nilIfEmpty
        return commodity ?? package ?? "商品"
    }

    var qtyLabel: String {
        let qty = max(1, quantity ?? 1)
        return "\(qty)\(Self.billingUnit(billingType))"
    }

    var priceValue: Double { max(0, price ?? 0) }

    var shipmentStatusLabel: String {
        shipmentStatusLabel(isPickup: false)
    }

    func shipmentStatusLabel(isPickup: Bool) -> String {
        stampText(isPickup: isPickup)
    }

    var isShipped: Bool { shipmentStatus == 2 }

    /// 快递已发货才可进物流轨迹；自提不跳
    func logisticsTrackingShoppingCartId(isPickup: Bool) -> String? {
        guard !isPickup, isShipped else { return nil }
        let trimmed = id?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 物流行右上角印章文案：只看本行 `shipmentStatus` + 履约方式
    func stampText(isPickup: Bool) -> String {
        if isPickup {
            return isShipped ? "已自提" : "待自提"
        }
        return isShipped ? "已发货" : "待发货"
    }

    /// 物流行右上角印章切图
    func stampAssetName(isPickup: Bool) -> String {
        if isPickup {
            return isShipped ? "order_detail_stamp_pickuped" : "order_detail_stamp_pending_pickup"
        }
        return isShipped ? "order_detail_stamp_shipped" : "order_detail_stamp_pending_ship"
    }

    /// 本行快递单号，去掉空白。复制用这个，不用展示文案截出来的片段。
    var logisticsTrackingNumber: String? {
        logisticsNumber?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    /// 已发货副文案：物流公司中文名 + 本行完整单号。
    /// 公司名走物流字典 `1372449897873281024`，编码对 `value`，展示 `name`。
    func shippedLogisticsText(orderVendor: String?, orderChineseName: String?) -> String? {
        guard let number = logisticsTrackingNumber else { return nil }
        let vendor = Self.logisticsCompanyDisplayName(
            code: logisticsVendor,
            orderVendor: orderVendor,
            orderChineseName: orderChineseName
        )
        return "\(vendor)：\(number)"
    }

    func logisticsSecondaryText(
        isPickup: Bool,
        orderVendor: String?,
        orderChineseName: String?
    ) -> String? {
        if isShipped {
            if isPickup { return nil }
            return shippedLogisticsText(orderVendor: orderVendor, orderChineseName: orderChineseName)
        }
        let time = presetDeliveryTime?.nilIfEmpty ?? "--"
        if isPickup {
            return "预计 \(time) 完成备货，可自提"
        }
        return "商家备货中，预计发货时间 \(time)"
    }

    /// 快递公司编码 → 中文名。与订单是同一家时，优先用接口给的 `logisticsChineseName`。
    /// 其余按物流字典 `value` 查 `name`。字典未命中时不展示拼音编码。
    private static func logisticsCompanyDisplayName(
        code: String?,
        orderVendor: String?,
        orderChineseName: String?
    ) -> String {
        let lineCode = code?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let orderCode = orderVendor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let orderName = orderChineseName?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        if !lineCode.isEmpty,
           lineCode.caseInsensitiveCompare(orderCode) == .orderedSame,
           let orderName {
            return orderName
        }
        let dict = DictionaryCacheService.shared
        if let mapped = dict.label(parent: .logistics, value: lineCode)
            ?? dict.label(parent: .logistics, value: lineCode.lowercased()) {
            return mapped
        }
        if lineCode.range(of: "\\p{Han}", options: .regularExpression) != nil {
            return lineCode
        }
        return "物流"
    }

    private static func billingUnit(_ type: Int?) -> String {
        DictionaryCacheService.shared.billingUnitLabel(type, default: "份")
    }

    private static func decodeFlexibleID<K: CodingKey>(
        _ container: KeyedDecodingContainer<K>,
        key: K
    ) -> String? {
        if let value = try? container.decodeIfPresent(String.self, forKey: key) {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let value = try? container.decodeIfPresent(Int64.self, forKey: key) { return String(value) }
        if let value = try? container.decodeIfPresent(Int.self, forKey: key) { return String(value) }
        return nil
    }

    private static func decodeFlexibleInt<K: CodingKey>(
        _ container: KeyedDecodingContainer<K>,
        key: K
    ) -> Int? {
        if let v = try? container.decodeIfPresent(Int.self, forKey: key) { return v }
        if let v = try? container.decodeIfPresent(Double.self, forKey: key) { return Int(v) }
        if let s = try? container.decodeIfPresent(String.self, forKey: key) {
            return Int(s.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    private static func decodeFlexibleDouble<K: CodingKey>(
        _ container: KeyedDecodingContainer<K>,
        key: K
    ) -> Double? {
        if let v = try? container.decodeIfPresent(Double.self, forKey: key) { return v }
        if let v = try? container.decodeIfPresent(Int.self, forKey: key) { return Double(v) }
        if let s = try? container.decodeIfPresent(String.self, forKey: key) {
            return Double(s.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }
}

/// 跳过无法解析的商品行元素
private struct FlexibleJSONValue: Decodable {
    init(from decoder: Decoder) throws {
        if let container = try? decoder.singleValueContainer() {
            if container.decodeNil() { return }
            if (try? container.decode(Bool.self)) != nil { return }
            if (try? container.decode(Int64.self)) != nil { return }
            if (try? container.decode(Double.self)) != nil { return }
            if (try? container.decode(String.self)) != nil { return }
        }
        _ = try? decoder.container(keyedBy: AnyCodingKey.self)
    }

    private struct AnyCodingKey: CodingKey {
        var stringValue: String
        var intValue: Int?
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { self.intValue = intValue; self.stringValue = "\(intValue)" }
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
