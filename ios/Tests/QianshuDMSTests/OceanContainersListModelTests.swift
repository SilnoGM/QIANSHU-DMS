import Foundation
import Networking
import OceanContainers
import Testing
@testable import QianshuDMS

@Suite("OceanContainersListModel")
@MainActor
struct OceanContainersListModelTests {
    @Test
    func personalListDefaultsSearchRefreshAndResetDetails() async {
        let service = FakeOceanContainersServing()
        let c1 = makeContainer(id: "c1", itemCount: 3, myItemCount: 1)
        let c2 = makeContainer(id: "c2", itemCount: 2, myItemCount: 2)
        service.listHandler = { _, query in
            OceanContainerPage(
                dataScope: .selfOnly,
                items: query.search == nil ? [c1, c2] : [c1],
                total: query.search == nil ? 25 : 1
            )
        }
        service.itemsHandler = { _, _, _, _ in
            OceanContainerLinePage(items: [self.makeLine(id: "l1", isMine: true)], total: 1)
        }
        let model = makeModel(service: service, permissions: ["sales-orders:read", "purchase-orders:read"])
        await model.loadInitialIfNeeded()
        #expect(service.listCalls.count == 1)
        #expect(service.listCalls[0].mode == .personal)
        #expect(service.listCalls[0].query.page == 1)
        #expect(service.listCalls[0].query.pageSize == 20)
        #expect(service.listCalls[0].query.search == nil)
        #expect(model.rows.count == 2)
        #expect(model.total == 25)
        #expect(model.hasMore)
        #expect(model.detailScope == .selfOnly)
        #expect(model.showsSourceColumn)
        #expect(model.summaryLabels.weight == "我的总毛重")
        #expect(model.summaryLabels.volume == "我的总材积")
        #expect(model.emptyDescription == "当前列表只显示包含你装柜明细的柜次，可查看全部柜次。")
        #expect(model.hasDetails(c1))
        #expect(model.hasDetails(c2))
        let line = makeLine(id: "l1", isMine: true, salesOrderID: "so-1", purchaseOrderID: "po-1")
        #expect(model.isLineMine(line))
        #expect(model.canOpenSource(kind: .sales, line: line))
        #expect(model.canOpenSource(kind: .purchase, line: line))

        await model.toggleExpanded(c2)
        #expect(model.isExpanded(c2.id))
        #expect(model.detailState(for: c2.id)?.status == .ready)
        #expect(service.itemsCalls.count == 1)
        #expect(service.itemsCalls[0].scope == .selfOnly)
        #expect(service.itemsCalls[0].page == 1)
        #expect(service.itemsCalls[0].pageSize == 20)

        model.updateKeyword("  C-1  ")
        await model.submitKeyword()
        #expect(model.keyword == "C-1")
        #expect(service.listCalls.count == 2)
        #expect(service.listCalls.last?.query.search == "C-1")
        #expect(service.listCalls.last?.query.page == 1)
        #expect(!model.isExpanded(c2.id))
        #expect(model.detailState(for: c2.id) == nil)
        #expect(model.rows.map(\.id) == ["c1"])
        #expect(model.total == 1)

        await model.refresh()
        #expect(service.listCalls.count == 3)
        #expect(service.listCalls.last?.query.page == 1)
        #expect(model.detailState(for: c2.id) == nil)
    }

    @Test
    func searchDebounceAndClear() async {
        let service = FakeOceanContainersServing()
        service.listHandler = { _, _ in OceanContainerPage(dataScope: .selfOnly, items: [], total: 0) }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        #expect(service.listCalls.count == 1)

        model.updateKeyword("  C-1 ")
        model.updateKeyword(" C-2 ")
        try? await Task.sleep(for: .milliseconds(380))
        #expect(model.keyword == "C-2")
        #expect(service.listCalls.count == 2)
        #expect(service.listCalls.last?.query.search == "C-2")

        model.updateKeyword("   ")
        try? await Task.sleep(for: .milliseconds(80))
        #expect(model.keyword == "")
        #expect(service.listCalls.last?.query.search == nil)
    }

    @Test
    func loadMoreContainersAndClampInvalidPage() async {
        let service = FakeOceanContainersServing()
        let rows = [makeContainer(id: "c1"), makeContainer(id: "c2")]
        service.listHandler = { _, query in
            if query.page == 1 {
                return OceanContainerPage(dataScope: .selfOnly, items: rows, total: 45)
            }
            return OceanContainerPage(
                dataScope: .selfOnly,
                items: [makeContainer(id: "c3")],
                total: 45
            )
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        await model.loadMoreIfNeeded(currentItem: rows[0])
        #expect(service.listCalls.count == 1)
        await model.loadMoreIfNeeded(currentItem: rows[1])
        #expect(service.listCalls.count == 2)
        #expect(service.listCalls.last?.query.page == 2)
        #expect(model.rows.count == 3)
        #expect(model.page == 2)
        #expect(model.hasMore)

        let clampService = FakeOceanContainersServing()
        var pageOneCalls = 0
        clampService.listHandler = { _, query in
            if query.page == 1 {
                pageOneCalls += 1
                return OceanContainerPage(
                    dataScope: .selfOnly,
                    items: pageOneCalls == 1 ? rows : [rows[0]],
                    total: pageOneCalls == 1 ? 45 : 15
                )
            }
            return OceanContainerPage(dataScope: .selfOnly, items: [], total: 15)
        }
        let clampModel = makeModel(service: clampService)
        await clampModel.loadInitialIfNeeded()
        await clampModel.loadMoreIfNeeded(currentItem: rows[1])
        #expect(clampService.listCalls.map(\.query.page) == [1, 2, 1])
        #expect(clampModel.page == 1)
        #expect(clampModel.total == 15)
        #expect(clampModel.rows.count == 1)
        #expect(!clampModel.hasMore)
    }

    @Test
    func detailsPaginationCacheEmptyAndLoadMoreError() async {
        let service = FakeOceanContainersServing()
        let c1 = makeContainer(id: "c1", itemCount: 25, myItemCount: 25)
        let empty = makeContainer(id: "c2", itemCount: 0, myItemCount: 0)
        service.listHandler = { _, _ in
            OceanContainerPage(dataScope: .selfOnly, items: [c1, empty], total: 2)
        }
        let first20 = (1...20).map { makeLine(id: "l\($0)", isMine: true) }
        let last5 = (21...25).map { makeLine(id: "l\($0)", isMine: true) }
        var pageTwoThrows = true
        service.itemsHandler = { _, page, _, _ in
            if page == 1 {
                return OceanContainerLinePage(items: first20, total: 25)
            }
            if pageTwoThrows {
                pageTwoThrows = false
                throw OceanContainerError.network(.transport)
            }
            return OceanContainerLinePage(items: last5, total: 25)
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        await model.toggleExpanded(c1)
        #expect(service.itemsCalls.count == 1)
        let detail = model.detailState(for: c1.id)
        #expect(detail?.status == .ready)
        #expect(detail?.items.count == 20)
        #expect(detail?.total == 25)
        #expect(detail?.hasMore == true)

        // 收起再展开使用本地缓存，不重复请求。
        await model.toggleExpanded(c1)
        #expect(!model.isExpanded(c1.id))
        await model.toggleExpanded(c1)
        #expect(service.itemsCalls.count == 1)
        #expect(model.isExpanded(c1.id))

        await model.loadMoreDetails(c1)
        #expect(service.itemsCalls.count == 2)
        #expect(service.itemsCalls.last?.page == 2)
        #expect(model.detailState(for: c1.id)?.items.count == 20)
        #expect(model.detailState(for: c1.id)?.loadMoreErrorMessage == "本柜次的个人明细加载失败，请重试。")
        #expect(model.detailState(for: c1.id)?.isLoadingMore == false)

        await model.loadMoreDetails(c1)
        #expect(service.itemsCalls.count == 3)
        let loaded = model.detailState(for: c1.id)
        #expect(loaded?.items.count == 25)
        #expect(loaded?.page == 2)
        #expect(loaded?.hasMore == false)
        #expect(loaded?.loadMoreErrorMessage == nil)

        // 无明细柜次展开不发起请求。
        await model.toggleExpanded(empty)
        #expect(service.itemsCalls.count == 3)
        #expect(model.isExpanded(empty.id))
        #expect(model.detailState(for: empty.id) == nil)
        #expect(!model.hasDetails(empty))
        #expect(model.emptyDetailsTitle(for: empty) == "本柜次暂无装柜明细")
    }

    @Test
    func detailTotalMismatchUpdatesCountClosesDrawerAndReloads() async {
        let service = FakeOceanContainersServing()
        var container = makeContainer(id: "c1", itemCount: 21, myItemCount: 21)
        let line1 = makeLine(id: "l1", isMine: true)
        let first20 = (1...20).map { makeLine(id: "l\($0)", isMine: true) }
        let twoLines = [makeLine(id: "n1", isMine: true), makeLine(id: "n2", isMine: true)]
        service.listHandler = { _, _ in
            OceanContainerPage(dataScope: .selfOnly, items: [container], total: 1)
        }
        service.detailHandler = { _, _, _ in line1 }
        var itemsCall = 0
        service.itemsHandler = { _, page, _, _ in
            itemsCall += 1
            if itemsCall == 1 {
                return OceanContainerLinePage(items: first20, total: 21)
            }
            if itemsCall == 2 {
                return OceanContainerLinePage(items: twoLines, total: 5)
            }
            return OceanContainerLinePage(items: twoLines, total: 5)
        }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        await model.toggleExpanded(container)
        await model.openLineDetail(container: container, line: line1)
        #expect(model.drawerTarget?.lineID == "l1")
        #expect(model.drawerLine?.id == "l1")
        #expect(model.detailState(for: container.id)?.items.count == 20)

        // 追加分页返回权威总数 5：回写计数、关闭抽屉并从第 1 页重载。
        await model.loadMoreDetails(container)
        #expect(service.itemsCalls.count == 3)
        #expect(service.itemsCalls.last?.page == 1)
        #expect(model.rows.first?.myItemCount == 5)
        #expect(model.drawerTarget == nil)
        let refreshed = model.detailState(for: container.id)
        #expect(refreshed?.status == .ready)
        #expect(refreshed?.items.count == 2)
        #expect(refreshed?.total == 5)
        #expect(refreshed?.page == 1)

        // 总数归零：更新计数并有空明细。
        let zeroService = FakeOceanContainersServing()
        let row = makeContainer(id: "c9", itemCount: 1, myItemCount: 1)
        zeroService.listHandler = { _, _ in
            OceanContainerPage(dataScope: .selfOnly, items: [row], total: 1)
        }
        zeroService.itemsHandler = { _, _, _, _ in
            OceanContainerLinePage(items: [], total: 0)
        }
        let zeroModel = makeModel(service: zeroService)
        await zeroModel.loadInitialIfNeeded()
        await zeroModel.toggleExpanded(row)
        #expect(zeroModel.rows.first?.myItemCount == 0)
        #expect(zeroModel.detailState(for: row.id)?.status == .ready)
        #expect(zeroModel.detailState(for: row.id)?.items.isEmpty == true)
        #expect(zeroModel.detailState(for: row.id)?.page == 1)
        container = row
        _ = container
    }

    @Test
    func allScopeAndAllModeRules() async {
        let service = FakeOceanContainersServing()
        let own = makeContainer(id: "own", itemCount: 5, myItemCount: 2)
        let other = makeContainer(id: "other", itemCount: 5, myItemCount: 0)
        let mineLine = makeLine(id: "mine", isMine: true, salesOrderID: "so-1", purchaseOrderID: "po-1")
        let otherLine = makeLine(id: "otherLine", isMine: false, salesOrderID: "so-2", purchaseOrderID: "po-2")
        service.listHandler = { mode, _ in
            OceanContainerPage(dataScope: .all, items: [own, other], total: 2)
        }
        service.itemsHandler = { _, _, _, _ in
            OceanContainerLinePage(items: [mineLine, otherLine], total: 2)
        }
        service.detailHandler = { _, lineID, _ in
            lineID == "mine" ? mineLine : otherLine
        }
        let personalAll = makeModel(service: service, permissions: ["sales-orders:read", "purchase-orders:read"])
        await personalAll.loadInitialIfNeeded()
        #expect(personalAll.detailScope == .all)
        #expect(personalAll.summaryLabels.weight == "整柜总毛重")
        #expect(personalAll.showsSourceColumn)
        #expect(personalAll.isLineMine(mineLine))
        #expect(!personalAll.isLineMine(otherLine))
        #expect(personalAll.canOpenSource(kind: .sales, line: mineLine))
        #expect(!personalAll.canOpenSource(kind: .sales, line: otherLine))
        await personalAll.toggleExpanded(own)
        #expect(service.itemsCalls.last?.scope == .all)
        #expect(personalAll.detailState(for: own.id)?.items.count == 2)
        #expect(await personalAll.resolveSource(containerID: own.id, line: mineLine, kind: .sales)
            == .sales("so-1"))
        #expect(await personalAll.resolveSource(containerID: own.id, line: otherLine, kind: .sales) == nil)

        let allMode = makeModel(service: service, mode: .all, permissions: ["sales-orders:read", "purchase-orders:read"])
        await allMode.loadInitialIfNeeded()
        #expect(service.listCalls.last?.mode == .all)
        #expect(allMode.detailScope == .all)
        #expect(!allMode.showsSourceColumn)
        #expect(!allMode.canOpenSource(kind: .sales, line: mineLine))
        #expect(allMode.emptyDescription == "有可查看的柜次后，将在这里展示。")
        let sourceCallsBefore = service.detailCalls.count
        #expect(await allMode.resolveSource(containerID: own.id, line: mineLine, kind: .sales) == nil)
        #expect(service.detailCalls.count == sourceCallsBefore)
    }

    @Test
    func drawerReFetchesAndHandlesErrorRetry() async {
        let service = FakeOceanContainersServing()
        let container = makeContainer(id: "c1", itemCount: 2, myItemCount: 2)
        let line = makeLine(id: "l1", isMine: true)
        service.listHandler = { _, _ in
            OceanContainerPage(dataScope: .selfOnly, items: [container], total: 1)
        }
        service.detailHandler = { _, _, _ in line }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        await model.openLineDetail(container: container, line: line)
        #expect(service.detailCalls.count == 1)
        #expect(service.detailCalls.last?.containerID == "c1")
        #expect(service.detailCalls.last?.lineID == "l1")
        #expect(service.detailCalls.last?.scope == .selfOnly)
        #expect(model.drawerTarget?.containerName == container.containerBatchName)
        #expect(model.drawerLine?.id == "l1")
        #expect(!model.isLoadingDrawer)
        #expect(model.drawerErrorMessage == nil)

        // 再次打开同一明细仍重新请求服务端。
        await model.openLineDetail(container: container, line: line)
        #expect(service.detailCalls.count == 2)

        service.detailError = OceanContainerError.network(.api(APIErrorResponse(
            statusCode: 404,
            code: "CONTAINER_LOADING_ITEM_NOT_FOUND",
            message: "不存在",
            fieldErrors: [:],
            requestId: nil
        )))
        await model.loadDrawerDetail()
        #expect(model.drawerLine == nil)
        #expect(model.drawerErrorMessage == "明细暂时无法查看，请重试或确认该明细仍归属于本人。")

        service.detailError = nil
        await model.loadDrawerDetail()
        #expect(model.drawerErrorMessage == nil)
        #expect(model.drawerLine?.id == "l1")

        model.closeLineDetail()
        #expect(model.drawerTarget == nil)
        #expect(model.drawerLine == nil)
        #expect(model.drawerErrorMessage == nil)

        var expired = false
        let expiringService = FakeOceanContainersServing()
        expiringService.listHandler = { _, _ in
            OceanContainerPage(dataScope: .selfOnly, items: [container], total: 1)
        }
        expiringService.detailError = OceanContainerError.missingToken
        let expiring = OceanContainersListModel(
            mode: .personal,
            service: expiringService,
            permissions: ["sales-orders:read"],
            onUnauthorized: { expired = true }
        )
        await expiring.loadInitialIfNeeded()
        await expiring.openLineDetail(container: container, line: line)
        #expect(expired)
    }

    @Test
    func sourceResolutionPermissionsAndErrors() async {
        let service = FakeOceanContainersServing()
        let container = makeContainer(id: "c1", itemCount: 2, myItemCount: 2)
        let line = makeLine(id: "l1", isMine: true, salesOrderID: "so-1", purchaseOrderID: "po-1")
        service.listHandler = { _, _ in
            OceanContainerPage(dataScope: .selfOnly, items: [container], total: 1)
        }
        service.detailHandler = { _, _, _ in line }
        let model = makeModel(service: service, permissions: ["sales-orders:read", "purchase-orders:read"])
        await model.loadInitialIfNeeded()
        #expect(await model.resolveSource(containerID: container.id, line: line, kind: .sales)
            == .sales("so-1"))
        #expect(service.detailCalls.count == 1)
        #expect(await model.resolveSource(containerID: container.id, line: line, kind: .purchase)
            == .purchase("po-1"))
        #expect(service.detailCalls.count == 2)
        #expect(model.resolvingSourceKey == nil)

        let salesOnly = makeModel(service: service, permissions: ["sales-orders:read"])
        await salesOnly.loadInitialIfNeeded()
        let detailCallsBefore = service.detailCalls.count
        #expect(await salesOnly.resolveSource(containerID: container.id, line: line, kind: .purchase) == nil)
        #expect(service.detailCalls.count == detailCallsBefore)

        service.detailHandler = { _, _, _ in
            self.makeLine(id: "l1", isMine: true, salesOrderID: nil, purchaseOrderID: nil)
        }
        #expect(await model.resolveSource(containerID: container.id, line: line, kind: .sales) == nil)
        #expect(model.actionErrorMessage != nil)

        service.detailError = OceanContainerError.network(.transport)
        #expect(await model.resolveSource(containerID: container.id, line: line, kind: .sales) == nil)
        #expect(model.actionErrorMessage != nil)

        service.detailError = nil
        service.detailHandler = { _, _, _ in line }
        // 个人页 ALL 范围非本人行不得解析来源。
        let allService = FakeOceanContainersServing()
        let otherLine = makeLine(id: "l2", isMine: false, salesOrderID: "so-2", purchaseOrderID: "po-2")
        allService.listHandler = { _, _ in
            OceanContainerPage(dataScope: .all, items: [container], total: 1)
        }
        allService.detailHandler = { _, _, _ in otherLine }
        let allModel = makeModel(service: allService, permissions: ["sales-orders:read", "purchase-orders:read"])
        await allModel.loadInitialIfNeeded()
        #expect(await allModel.resolveSource(containerID: container.id, line: otherLine, kind: .sales) == nil)
        #expect(allService.detailCalls.isEmpty)
    }

    @Test
    func listAndDetailErrorsAndUnauthorized() async {
        let service = FakeOceanContainersServing()
        service.listError = OceanContainerError.network(.api(APIErrorResponse(
            statusCode: 500,
            code: "INTERNAL_ERROR",
            message: "内部错误",
            fieldErrors: [:],
            requestId: nil
        )))
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        #expect(model.errorMessage == "柜次列表加载失败，请重试。")
        #expect(model.rows.isEmpty)

        let allMode = makeModel(service: service, mode: .all)
        await allMode.loadInitialIfNeeded()
        #expect(allMode.errorMessage == "全部柜次列表加载失败，请重试。")

        service.listError = nil
        let container = makeContainer(id: "c1", itemCount: 2, myItemCount: 2)
        var listCalls = 0
        service.listHandler = { _, _ in
            listCalls += 1
            if listCalls == 2 {
                throw OceanContainerError.network(.api(APIErrorResponse(
                    statusCode: 500,
                    code: "INTERNAL_ERROR",
                    message: "失败",
                    fieldErrors: [:],
                    requestId: nil
                )))
            }
            return OceanContainerPage(dataScope: .selfOnly, items: [container], total: 1)
        }
        await model.retryInitial()
        #expect(model.errorMessage == nil)
        #expect(model.rows.count == 1)
        service.itemsError = OceanContainerError.network(.transport)
        await model.toggleExpanded(container)
        #expect(model.detailState(for: container.id)?.status == .failed)
        #expect(model.detailState(for: container.id)?.errorMessage == "本柜次的个人明细加载失败，请重试。")
        service.itemsError = nil
        service.itemsHandler = { _, _, _, _ in
            OceanContainerLinePage(items: [self.makeLine(id: "l1", isMine: true)], total: 1)
        }
        await model.retryDetails(container)
        #expect(model.detailState(for: container.id)?.status == .ready)
        #expect(model.detailState(for: container.id)?.items.count == 1)

        var expired = false
        let unauth = FakeOceanContainersServing()
        unauth.listError = OceanContainerError.missingToken
        let expiring = OceanContainersListModel(
            mode: .personal,
            service: unauth,
            permissions: ["sales-orders:read"],
            onUnauthorized: { expired = true }
        )
        await expiring.loadInitialIfNeeded()
        #expect(expired)

        let notConfigured = OceanContainersListModel(
            mode: .personal,
            service: nil,
            permissions: [],
            onUnauthorized: {}
        )
        await notConfigured.loadInitialIfNeeded()
        #expect(notConfigured.errorMessage == "海运柜次服务暂不可用，请稍后重试")
    }

    @Test
    func modifyAndPackagingActionEligibility() async {
        let service = FakeOceanContainersServing()
        let woodenWarehouse = "SLH.SZ.BA.SJJD.HSNP.B5"
        let container = makeContainer(
            id: "c1",
            itemCount: 2,
            myItemCount: 1,
            warehouseValue: woodenWarehouse
        )
        let normalContainer = makeContainer(
            id: "c2",
            itemCount: 2,
            myItemCount: 1,
            warehouseValue: "WH-1"
        )
        let mineLine = makeLine(id: "l1", isMine: true)
        let otherLine = makeLine(id: "l2", isMine: false)
        let noShipmentLine = makeLine(id: "l3", isMine: true, shipmentID: nil)

        let readOnly = makeModel(service: service, permissions: ["sales-orders:read"])
        #expect(!readOnly.canModifyLines)
        #expect(!readOnly.showsPackagingReportAction(container: container))
        #expect(!readOnly.canOpenPackagingReport(container: container, line: mineLine))

        let modifier = makeModel(
            service: service,
            permissions: ["sales-orders:read", "sales-orders:update"]
        )
        #expect(modifier.canModifyLines)
        #expect(!modifier.showsPackagingReportAction(container: container))
        #expect(!modifier.canOpenPackagingReport(container: container, line: mineLine))

        let packager = makeModel(
            service: service,
            permissions: ["sales-orders:read", "packaging-costs:create"]
        )
        #expect(!packager.canModifyLines)
        #expect(packager.showsPackagingReportAction(container: container))
        #expect(packager.canOpenPackagingReport(container: container, line: mineLine))
        #expect(!packager.canOpenPackagingReport(container: container, line: otherLine))
        #expect(!packager.canOpenPackagingReport(container: container, line: noShipmentLine))
        #expect(!packager.showsPackagingReportAction(container: normalContainer))
        #expect(!packager.canOpenPackagingReport(container: normalContainer, line: mineLine))

        let brdw = makeModel(
            service: service,
            permissions: ["sales-orders:read", "packaging-costs:create"]
        )
        let brdwContainer = makeContainer(
            id: "c3",
            itemCount: 1,
            myItemCount: 1,
            warehouseValue: "SLH.SZ.BA.SJ.BRDWLY.17-21"
        )
        #expect(brdw.showsPackagingReportAction(container: brdwContainer))
        #expect(brdw.canOpenPackagingReport(container: brdwContainer, line: mineLine))

        let allMode = makeModel(
            service: service,
            mode: .all,
            permissions: [
                "sales-orders:read",
                "sales-orders:update",
                "packaging-costs:create",
            ]
        )
        #expect(!allMode.canModifyLines)
        #expect(!allMode.showsPackagingReportAction(container: container))
        #expect(!allMode.canOpenPackagingReport(container: container, line: mineLine))
    }

    @Test
    func refreshContainerDetailsClosesDrawerKeepsExpandedAndReloadsLoadedPages() async {
        let service = FakeOceanContainersServing()
        let container = makeContainer(id: "c1", itemCount: 25, myItemCount: 25)
        let first20 = (1...20).map { makeLine(id: "l\($0)", isMine: true) }
        let last5 = (21...25).map { makeLine(id: "l\($0)", isMine: true) }
        let updatedFirst20 = (1...20).map { makeLine(id: "new\($0)", isMine: true) }
        let updatedLast5 = (21...25).map { makeLine(id: "new\($0)", isMine: true) }
        service.listHandler = { _, _ in
            OceanContainerPage(dataScope: .selfOnly, items: [container], total: 1)
        }
        var refreshed = false
        service.itemsHandler = { _, page, _, _ in
            if refreshed {
                return OceanContainerLinePage(
                    items: page == 1 ? updatedFirst20 : updatedLast5,
                    total: 25
                )
            }
            return OceanContainerLinePage(
                items: page == 1 ? first20 : last5,
                total: 25
            )
        }
        service.detailHandler = { _, _, _ in first20[0] }
        let model = makeModel(service: service)
        await model.loadInitialIfNeeded()
        await model.toggleExpanded(container)
        await model.loadMoreDetails(container)
        await model.openLineDetail(container: container, line: first20[0])
        #expect(model.detailState(for: container.id)?.page == 2)
        #expect(model.detailState(for: container.id)?.items.count == 25)
        #expect(model.drawerTarget != nil)

        refreshed = true
        await model.refreshContainerDetails(containerID: container.id)
        #expect(model.drawerTarget == nil)
        #expect(model.isExpanded(container.id))
        #expect(service.itemsCalls.map(\.page) == [1, 2, 1, 2])
        #expect(service.itemsCalls.allSatisfy { $0.scope == .selfOnly })
        let detail = model.detailState(for: container.id)
        #expect(detail?.status == .ready)
        #expect(detail?.page == 2)
        #expect(detail?.items.count == 25)
        #expect(detail?.items.first?.id == "new1")
        #expect(detail?.items.last?.id == "new25")
        #expect(detail?.total == 25)
        #expect(service.listCalls.count == 1)

        // 明细已加载页数在刷新时减少总数：按新总数停止，不继续请求越界页。
        let shrinkService = FakeOceanContainersServing()
        let shrinkContainer = makeContainer(id: "c9", itemCount: 25, myItemCount: 25)
        let shrinkFirst20 = (1...20).map { makeLine(id: "s\($0)", isMine: true) }
        shrinkService.listHandler = { _, _ in
            OceanContainerPage(dataScope: .selfOnly, items: [shrinkContainer], total: 1)
        }
        var shrinkPhase = 0
        shrinkService.itemsHandler = { _, page, _, _ in
            if shrinkPhase == 0 {
                return OceanContainerLinePage(
                    items: page == 1 ? shrinkFirst20 : [makeLine(id: "s21", isMine: true)],
                    total: page == 1 ? 21 : 21
                )
            }
            return OceanContainerLinePage(
                items: Array(shrinkFirst20.prefix(5)),
                total: 5
            )
        }
        shrinkService.detailHandler = { _, _, _ in shrinkFirst20[0] }
        let shrinkModel = makeModel(service: shrinkService)
        await shrinkModel.loadInitialIfNeeded()
        await shrinkModel.toggleExpanded(shrinkContainer)
        await shrinkModel.loadMoreDetails(shrinkContainer)
        shrinkPhase = 1
        await shrinkModel.refreshContainerDetails(containerID: shrinkContainer.id)
        #expect(shrinkService.itemsCalls.filter { $0.page == 1 }.count == 2)
        #expect(shrinkModel.detailState(for: shrinkContainer.id)?.items.count == 5)
        #expect(shrinkModel.detailState(for: shrinkContainer.id)?.hasMore == false)

        // 未展开明细的柜次不发起刷新请求。
        let before = shrinkService.itemsCalls.count
        await shrinkModel.refreshContainerDetails(containerID: "missing")
        #expect(shrinkService.itemsCalls.count == before)
    }

    // MARK: - 夹具与替身

    private func makeModel(
        service: FakeOceanContainersServing,
        mode: OceanContainerListMode = .personal,
        permissions: [String] = ["sales-orders:read"]
    ) -> OceanContainersListModel {
        OceanContainersListModel(
            mode: mode,
            service: service,
            permissions: permissions,
            onUnauthorized: {}
        )
    }

    private func makeContainer(
        id: String,
        itemCount: Int = 2,
        myItemCount: Int = 1,
        warehouseValue: String = "WH-1"
    ) -> OceanContainerOverview {
        OceanContainerOverview(
            id: id,
            containerBatchNo: "NO-\(id)",
            containerBatchName: "柜次 \(id)",
            loadingDate: "2026-12-30",
            warehouseValue: warehouseValue,
            warehouseName: "仓库 1",
            itemCount: itemCount,
            myItemCount: myItemCount,
            grossWeightKgTotal: "12.50",
            volumeCaiTotal: "1.00"
        )
    }

    private func makeLine(
        id: String,
        isMine: Bool,
        salesOrderID: String? = nil,
        purchaseOrderID: String? = nil,
        shipmentID: String? = "ship-1"
    ) -> OceanContainerLine {
        OceanContainerLine(
            id: id,
            containerBatchID: "c1",
            lineNumber: 1,
            oceanShippingMarkText: "MK-\(id)",
            goodsName: "货物 \(id)",
            shippingMark: "SM",
            shipmentNo: "SH/1",
            salesOrderID: salesOrderID,
            salesOrderNo: salesOrderID == nil ? nil : "SO/1",
            purchaseOrderID: purchaseOrderID,
            purchaseOrderNo: purchaseOrderID == nil ? nil : "PO/1",
            recipientName: "张三",
            recipientPhone: "0983",
            recipientAddress: "台北市",
            codAmountTwd: "100.00",
            warehouseReceiptReference: "W1",
            packageCount: 1,
            packageUnit: nil,
            remark: nil,
            version: 1,
            grossWeightKg: "10.00",
            lengthCm: "10",
            widthCm: "20",
            heightCm: "30",
            volumeCai: "1.00",
            shipmentID: isMine ? shipmentID : nil,
            isMine: isMine
        )
    }
}

private final class FakeOceanContainersServing: OceanContainersServing, @unchecked Sendable {
    var listHandler: (OceanContainerListMode, OceanContainerQuery) async throws -> OceanContainerPage = { _, _ in
        fatalError("listHandler not configured")
    }
    var itemsHandler: (String, Int, Int, OceanContainerDataScope) async throws -> OceanContainerLinePage = { _, _, _, _ in
        fatalError("itemsHandler not configured")
    }
    var detailHandler: (String, String, OceanContainerDataScope) async throws -> OceanContainerLine = { _, _, _ in
        fatalError("detailHandler not configured")
    }
    var changeHandler: (String, String, String, Int, OceanContainerChangeIntent) async throws -> OceanContainerChangeResult = { _, _, _, _, _ in
        fatalError("changeHandler not configured")
    }
    var undoHandler: (String, String, String, String, Int) async throws -> OceanContainerChangeResult = { _, _, _, _, _ in
        fatalError("undoHandler not configured")
    }
    var listError: Error?
    var itemsError: Error?
    var detailError: Error?
    var changeError: Error?
    var undoError: Error?

    private(set) var listCalls: [(mode: OceanContainerListMode, query: OceanContainerQuery)] = []
    private(set) var itemsCalls: [(containerID: String, page: Int, pageSize: Int, scope: OceanContainerDataScope)] = []
    private(set) var detailCalls: [(containerID: String, lineID: String, scope: OceanContainerDataScope)] = []
    private(set) var changeCalls: [(containerID: String, lineID: String, requestKey: String, expectedVersion: Int, intent: OceanContainerChangeIntent)] = []
    private(set) var undoCalls: [(containerID: String, lineID: String, changeID: String, requestKey: String, expectedVersion: Int)] = []

    func list(mode: OceanContainerListMode, query: OceanContainerQuery) async throws -> OceanContainerPage {
        listCalls.append((mode, query))
        if let listError { throw listError }
        return try await listHandler(mode, query)
    }

    func items(
        containerID: String,
        page: Int,
        pageSize: Int,
        scope: OceanContainerDataScope
    ) async throws -> OceanContainerLinePage {
        itemsCalls.append((containerID, page, pageSize, scope))
        if let itemsError { throw itemsError }
        return try await itemsHandler(containerID, page, pageSize, scope)
    }

    func lineDetail(
        containerID: String,
        lineID: String,
        scope: OceanContainerDataScope
    ) async throws -> OceanContainerLine {
        detailCalls.append((containerID, lineID, scope))
        if let detailError { throw detailError }
        return try await detailHandler(containerID, lineID, scope)
    }

    func changeLine(
        containerID: String,
        lineID: String,
        requestKey: String,
        expectedVersion: Int,
        intent: OceanContainerChangeIntent
    ) async throws -> OceanContainerChangeResult {
        changeCalls.append((containerID, lineID, requestKey, expectedVersion, intent))
        if let changeError { throw changeError }
        return try await changeHandler(containerID, lineID, requestKey, expectedVersion, intent)
    }

    func undoLineChange(
        containerID: String,
        lineID: String,
        changeID: String,
        requestKey: String,
        expectedVersion: Int
    ) async throws -> OceanContainerChangeResult {
        undoCalls.append((containerID, lineID, changeID, requestKey, expectedVersion))
        if let undoError { throw undoError }
        return try await undoHandler(containerID, lineID, changeID, requestKey, expectedVersion)
    }
}
