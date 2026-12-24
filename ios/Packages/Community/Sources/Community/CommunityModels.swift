import Foundation
import Networking

/// 社群帖子分类；取值与服务端枚举一致，文案沿用 Web 社群板块。
public enum CommunityCategory: String, CaseIterable, Sendable, Hashable {
    case industryNews = "INDUSTRY_NEWS"
    case experience = "EXPERIENCE"
    case tips = "TIPS"
    case chatter = "CHATTER"

    /// 分类中文名称。
    public var title: String {
        switch self {
        case .industryNews: "行业资讯"
        case .experience: "经验分享"
        case .tips: "使用技巧"
        case .chatter: "闲杂吐槽"
        }
    }

    var apiValue: CommunityCategoryValue {
        switch self {
        case .industryNews: .industryNews
        case .experience: .experience
        case .tips: .tips
        case .chatter: .chatter
        }
    }

    init(apiValue: CommunityCategoryValue) {
        switch apiValue {
        case .industryNews: self = .industryNews
        case .experience: self = .experience
        case .tips: self = .tips
        case .chatter: self = .chatter
        }
    }
}

/// 信息流筛选条件：全部、精选或某个分类，与服务端查询参数一一对应。
public enum CommunityPostFilter: Hashable, Sendable {
    case all
    case featured
    case category(CommunityCategory)

    /// 筛选项标题。
    public var title: String {
        switch self {
        case .all: "全部"
        case .featured: "精选帖子"
        case .category(let category): category.title
        }
    }

    /// 与详情页“上一篇/下一篇”联动时使用的分类上下文；精选与全部不限定分类。
    public var categoryContext: CommunityCategory? {
        if case .category(let category) = self {
            return category
        }
        return nil
    }

    /// 信息流筛选项顺序。
    public static let allCases: [CommunityPostFilter] = [
        .all,
        .featured,
        .category(.industryNews),
        .category(.experience),
        .category(.tips),
        .category(.chatter),
    ]
}

/// 评论排序方式。
public enum CommunityCommentSort: String, Sendable, CaseIterable, Hashable {
    case time
    case hot

    /// 排序选项标题。
    public var title: String {
        switch self {
        case .time: "按时间"
        case .hot: "按热度"
        }
    }

    var apiValue: CommunityCommentSortValue {
        switch self {
        case .time: .time
        case .hot: .hot
        }
    }
}

/// 社群作者信息。
public struct CommunityAuthor: Sendable, Equatable, Hashable, Identifiable {
    public let id: String
    public let displayName: String
    public let avatarUrl: String?

    public init(id: String, displayName: String, avatarUrl: String? = nil) {
        self.id = id
        self.displayName = displayName
        self.avatarUrl = avatarUrl
    }
}

/// 社群帖子模型。
public struct CommunityPost: Sendable, Equatable, Identifiable {
    public let id: String
    public let author: CommunityAuthor
    public let category: CommunityCategory
    public let title: String
    public let content: String
    public let contentHtml: String?
    public let isFeatured: Bool
    public let publishedAt: Date
    public let updatedAt: Date
    public let editedAt: Date?
    public var viewCount: Int
    public var likeCount: Int
    public var commentCount: Int
    public var likedByMe: Bool
    public let isOwn: Bool

    public init(
        id: String,
        author: CommunityAuthor,
        category: CommunityCategory,
        title: String,
        content: String,
        contentHtml: String?,
        isFeatured: Bool,
        publishedAt: Date,
        updatedAt: Date,
        editedAt: Date?,
        viewCount: Int,
        likeCount: Int,
        commentCount: Int,
        likedByMe: Bool,
        isOwn: Bool
    ) {
        self.id = id
        self.author = author
        self.category = category
        self.title = title
        self.content = content
        self.contentHtml = contentHtml
        self.isFeatured = isFeatured
        self.publishedAt = publishedAt
        self.updatedAt = updatedAt
        self.editedAt = editedAt
        self.viewCount = viewCount
        self.likeCount = likeCount
        self.commentCount = commentCount
        self.likedByMe = likedByMe
        self.isOwn = isOwn
    }
}

/// 社群评论模型；`replies` 嵌套服务端返回的已发布回复。
public struct CommunityComment: Sendable, Equatable, Identifiable {
    public let id: String
    public let postId: String
    public let parentId: String?
    public let rootId: String?
    public let depth: Int
    public let author: CommunityAuthor
    public let replyTo: CommunityAuthor?
    public let content: String
    public let createdAt: Date
    public let isOwn: Bool
    public let isPinned: Bool
    public let replies: [CommunityComment]

    public init(
        id: String,
        postId: String,
        parentId: String?,
        rootId: String?,
        depth: Int,
        author: CommunityAuthor,
        replyTo: CommunityAuthor?,
        content: String,
        createdAt: Date,
        isOwn: Bool,
        isPinned: Bool,
        replies: [CommunityComment]
    ) {
        self.id = id
        self.postId = postId
        self.parentId = parentId
        self.rootId = rootId
        self.depth = depth
        self.author = author
        self.replyTo = replyTo
        self.content = content
        self.createdAt = createdAt
        self.isOwn = isOwn
        self.isPinned = isPinned
        self.replies = replies
    }
}

/// 社群帖子分页结果。
public struct CommunityPostPage: Sendable, Equatable {
    public let items: [CommunityPost]
    public let page: Int
    public let pageSize: Int
    public let total: Int

    public init(items: [CommunityPost], page: Int, pageSize: Int, total: Int) {
        self.items = items
        self.page = page
        self.pageSize = pageSize
        self.total = total
    }
}

/// 社群评论分页结果。
public struct CommunityCommentPage: Sendable, Equatable {
    public let items: [CommunityComment]
    public let page: Int
    public let pageSize: Int
    public let rootTotal: Int
    public let total: Int

    public init(
        items: [CommunityComment],
        page: Int,
        pageSize: Int,
        rootTotal: Int,
        total: Int
    ) {
        self.items = items
        self.page = page
        self.pageSize = pageSize
        self.rootTotal = rootTotal
        self.total = total
    }
}

/// 点赞/取消点赞结果。
public struct CommunityLikeResult: Sendable, Equatable {
    public let liked: Bool
    public let likeCount: Int

    public init(liked: Bool, likeCount: Int) {
        self.liked = liked
        self.likeCount = likeCount
    }
}

/// 浏览上报结果。
public struct CommunityViewResult: Sendable, Equatable {
    public let counted: Bool
    public let viewCount: Int

    public init(counted: Bool, viewCount: Int) {
        self.counted = counted
        self.viewCount = viewCount
    }
}

/// 相邻帖子结果。
public struct CommunityPostNeighbors: Sendable, Equatable {
    public let previous: CommunityPost?
    public let next: CommunityPost?

    public init(previous: CommunityPost?, next: CommunityPost?) {
        self.previous = previous
        self.next = next
    }
}

/// 正文图片上传结果。
public struct CommunityPostImageUploadResult: Sendable, Equatable {
    public let mediaAssetId: String
    public let fileName: String

    public init(mediaAssetId: String, fileName: String) {
        self.mediaAssetId = mediaAssetId
        self.fileName = fileName
    }
}

/// 社群接口统一错误：保留业务码与字段错误，并给出稳定的界面文案。
public enum CommunityError: Error, Sendable, Equatable {
    case network(NetworkError)
    case missingToken
    case storage

    /// 服务端结构化错误（如有）。
    public var apiError: APIErrorResponse? {
        if case .network(.api(let response)) = self {
            return response
        }
        return nil
    }

    /// 可直接展示给用户的文案。
    public var userMessage: String {
        switch self {
        case .network(.api(let response)):
            if response.statusCode == 401 {
                return "登录已失效，请重新登录"
            }
            return response.message
        case .network(let error):
            return error.userMessage
        case .missingToken:
            return "登录已失效，请重新登录"
        case .storage:
            return "无法读取登录状态，请重试"
        }
    }

    /// 是否为登录失效，需要 AppSession 回到登录页。
    public var isUnauthorized: Bool {
        switch self {
        case .missingToken:
            return true
        default:
            return apiError?.statusCode == 401
        }
    }

    /// 帖子/评论不存在或已隐藏。
    public var isNotFound: Bool {
        apiError?.statusCode == 404
    }

    /// 状态冲突（例如帖子已被隐藏/编辑时状态变化）。
    public var isConflict: Bool {
        apiError?.statusCode == 409
    }

    /// 字段级校验错误映射。
    public var fieldErrors: [String: [String]] {
        apiError?.fieldErrors ?? [:]
    }
}

/// 帖子编辑草稿（由编辑器产出，供创建与更新复用）。
public struct CommunityPostDraft: Sendable, Equatable {
    public var category: CommunityCategory
    public var title: String
    public var contentHTML: String
    public var plainText: String

    public init(
        category: CommunityCategory = .experience,
        title: String = "",
        contentHTML: String = "",
        plainText: String = ""
    ) {
        self.category = category
        self.title = title
        self.contentHTML = contentHTML
        self.plainText = plainText
    }
}
