import Community
import Foundation
import Networking
import Testing

@testable import QianshuDMS

@Suite("CommunityPostEditorModel")
@MainActor
struct CommunityPostEditorModelTests {
    @Test
    func createValidatesAndSendsHTMLWithExtractedPlainText() async {
        let service = FakeCommunityService()
        let created = makeCommunityPost(id: "new-post", category: .tips, title: "标题")
        service.createResponse = created
        let model = CommunityPostEditorModel(
            postID: nil,
            initialCategory: .experience,
            service: service,
            onUnauthorized: {}
        )
        await model.loadIfNeeded()

        #expect(await model.submit() == nil)
        #expect(model.titleError == "请输入标题")
        #expect(model.contentError == "请输入正文")

        model.updateCategory(.tips)
        model.updateTitle(" 标题 ")
        model.updateHTML("<p>第一行<br />第二行</p><h2>小标题</h2>")
        #expect(model.plainText == "第一行\n第二行\n小标题")
        #expect(model.imageCount == 0)
        #expect(model.hasUnsavedChanges)

        let saved = await model.submit()
        #expect(saved?.id == "new-post")
        #expect(service.createInput?.category == .tips)
        #expect(service.createInput?.title == "标题")
        #expect(service.createInput?.content == "第一行\n第二行\n小标题")
        #expect(service.createInput?.contentHTML == "<p>第一行<br />第二行</p><h2>小标题</h2>")
        #expect(!model.hasUnsavedChanges)
    }

    @Test
    func editLoadsOwnRichPostAndRejectsOtherAuthor() async {
        let service = FakeCommunityService()
        service.postResponse = makeCommunityPost(
            id: "post-1",
            content: "纯文本摘要",
            contentHTML: "<p><strong>富文本</strong></p><img data-community-asset-id=\"00000000-0000-4000-8000-000000000001\" />",
            isOwn: true
        )
        let model = CommunityPostEditorModel(
            postID: "post-1",
            initialCategory: .experience,
            service: service,
            onUnauthorized: {}
        )
        await model.loadIfNeeded()
        #expect(model.isEditing)
        #expect(model.title == "示例标题")
        #expect(model.html.contains("<strong>富文本</strong>"))
        #expect(model.imageCount == 1)
        #expect(!model.hasUnsavedChanges)

        service.postResponse = makeCommunityPost(id: "post-2", isOwn: false)
        let foreignModel = CommunityPostEditorModel(
            postID: "post-2",
            initialCategory: .experience,
            service: service,
            onUnauthorized: {}
        )
        await foreignModel.loadIfNeeded()
        #expect(foreignModel.loadErrorMessage == "只能编辑自己的帖子")
    }

    @Test
    func uploadValidatesTypeAndSizeAndMapsErrors() async {
        let service = FakeCommunityService()
        let model = CommunityPostEditorModel(
            postID: nil,
            initialCategory: .experience,
            service: service,
            onUnauthorized: {}
        )
        let assetID = await model.uploadImage(data: Data([1, 2]), fileName: "a.png", mimeType: "image/png")
        #expect(assetID == service.uploadResponse.mediaAssetId)
        #expect(service.uploadInput?.mimeType == "image/png")

        let unsupported = await model.uploadImage(data: Data([1]), fileName: "a.gif", mimeType: "image/gif")
        #expect(unsupported == nil)
        #expect(model.bannerMessage == "仅支持 JPEG、PNG、WebP 图片")

        let tooLarge = await model.uploadImage(data: Data(repeating: 0, count: 5 * 1024 * 1024 + 1), fileName: "a.png", mimeType: "image/png")
        #expect(tooLarge == nil)
        #expect(model.bannerMessage == "正文图片不得超过 5 MiB")

        service.uploadError = CommunityError.network(.api(APIErrorResponse(
            statusCode: 401,
            code: "AUTHENTICATION_REQUIRED",
            message: "需要登录"
        )))
        var expired = false
        let expiredModel = CommunityPostEditorModel(
            postID: nil,
            initialCategory: .experience,
            service: service,
            onUnauthorized: { expired = true }
        )
        _ = await expiredModel.uploadImage(data: Data([1]), fileName: "a.png", mimeType: "image/png")
        #expect(expired)
    }

    @Test
    func updateMapsServerFieldErrors() async {
        let service = FakeCommunityService()
        service.updateError = CommunityError.network(.api(APIErrorResponse(
            statusCode: 422,
            code: "VALIDATION_FAILED",
            message: "请求参数校验失败",
            fieldErrors: ["title": ["标题不能包含换行"], "content": ["正文不能超过 5000 个字符"]]
        )))
        let model = CommunityPostEditorModel(
            postID: "post-1",
            initialCategory: .experience,
            service: service,
            onUnauthorized: {}
        )
        service.postResponse = makeCommunityPost(id: "post-1")
        await model.loadIfNeeded()
        model.updateTitle("新标题")
        model.updateHTML("<p>新正文</p>")
        let result = await model.submit()
        #expect(result == nil)
        #expect(model.titleError == "标题不能包含换行")
        #expect(model.contentError == "正文不能超过 5000 个字符")
    }
}
