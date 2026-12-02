import Foundation

struct ChannelInfo {
    var channelId = ""
    var handle = ""
    var title = ""
    var description = ""
    var thumb = ""
    var country = ""
    var publishedAt = ""
    var subscribers: Int64 = -1
    var views: Int64 = -1
    var videos: Int64 = -1
    var hiddenSubs = false
}

struct ChannelRef {
    var id = ""
    var handle = ""
    var username = ""
    var custom = ""
    var videoId = ""
}

struct YTError: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}

enum YouTubeAPI {
    static let base = "https://www.googleapis.com/youtube/v3"

    // MARK: - Phân tích link

    static func parse(_ raw: String) throws -> ChannelRef {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: "\"'<>"))
        if s.isEmpty { throw YTError("link trống") }

        if s.range(of: "^UC[A-Za-z0-9_-]{22}$", options: .regularExpression) != nil {
            return ChannelRef(id: s)
        }
        if s.hasPrefix("@"), s.count > 1, !s.contains("/"), !s.contains(" ") {
            return ChannelRef(handle: String(s.dropFirst()))
        }
        if !s.contains("://") { s = "https://" + s }

        var url = URL(string: s)
        if url == nil {
            var allowed = CharacterSet.urlHostAllowed
            allowed.formUnion(.urlPathAllowed)
            allowed.formUnion(.urlQueryAllowed)
            allowed.insert(charactersIn: ":/?&=#%@")
            if let enc = s.addingPercentEncoding(withAllowedCharacters: allowed) { url = URL(string: enc) }
        }
        guard let u = url, var host = u.host?.lowercased() else { throw YTError("link không hợp lệ") }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        if host.hasPrefix("m.") { host.removeFirst(2) }

        let parts = u.path.split(separator: "/").map(String.init)

        if host == "youtu.be" {
            if let first = parts.first { return ChannelRef(videoId: first) }
            throw YTError("link không hợp lệ")
        }
        guard host == "youtube.com" || host == "music.youtube.com" || host == "studio.youtube.com" else {
            throw YTError("đây không phải link YouTube")
        }
        guard let first = parts.first else { throw YTError("link không trỏ tới một kênh cụ thể") }

        if first.hasPrefix("@") {
            return ChannelRef(handle: String(first.dropFirst()))
        }
        if parts.count > 1 {
            let second = parts[1]
            switch first {
            case "channel":
                if second.range(of: "^UC[A-Za-z0-9_-]{22}$", options: .regularExpression) != nil {
                    return ChannelRef(id: second)
                }
            case "c": return ChannelRef(custom: second)
            case "user": return ChannelRef(username: second)
            case "shorts", "live": return ChannelRef(videoId: second)
            default: break
            }
        }
        if first == "watch",
           let v = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value {
            return ChannelRef(videoId: v)
        }
        throw YTError("không nhận ra dạng link kênh này (dùng youtube.com/@tenkenh hoặc youtube.com/channel/UC…)")
    }

    // MARK: - Gọi API

    private static func get(_ path: String, _ query: [String: String], key: String) async throws -> [String: Any] {
        var comps = URLComponents(string: base + path)!
        var items = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        items.append(URLQueryItem(name: "key", value: key))
        comps.queryItems = items
        // "@" trong forHandle phải được mã hoá đúng
        comps.percentEncodedQuery = comps.percentEncodedQuery?.replacingOccurrences(of: "@", with: "%40")
        guard let url = comps.url else { throw YTError("link không hợp lệ") }

        let result: (Data, URLResponse)
        do {
            result = try await URLSession.shared.data(from: url)
        } catch {
            throw YTError("không kết nối được tới YouTube (kiểm tra mạng): \(error.localizedDescription)")
        }
        let data = result.0
        let code = (result.1 as? HTTPURLResponse)?.statusCode ?? 0
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        if code != 200 {
            if let e = obj["error"] as? [String: Any] {
                let msg = e["message"] as? String ?? ""
                let reason = ((e["errors"] as? [[String: Any]])?.first?["reason"] as? String) ?? ""
                switch reason {
                case "quotaExceeded", "dailyLimitExceeded":
                    throw YTError("API key đã hết hạn mức trong ngày (quota). Thử lại vào ngày mai hoặc dùng key khác")
                case "keyInvalid", "badRequest":
                    if msg.lowercased().contains("api key") { throw YTError("API key không hợp lệ — kiểm tra lại trong Cài đặt") }
                case "accessNotConfigured", "forbidden":
                    throw YTError("API key chưa bật YouTube Data API v3 (hoặc bị hạn chế): \(msg)")
                default: break
                }
                throw YTError("YouTube API lỗi \(code): \(msg)")
            }
            throw YTError("YouTube API trả mã \(code)")
        }
        return obj
    }

    private static func toInfo(_ it: [String: Any]) -> ChannelInfo {
        let sn = it["snippet"] as? [String: Any] ?? [:]
        let st = it["statistics"] as? [String: Any] ?? [:]
        func n(_ k: String) -> Int64 { Int64((st[k] as? String) ?? "") ?? -1 }

        var info = ChannelInfo()
        info.channelId = it["id"] as? String ?? ""
        info.title = sn["title"] as? String ?? ""
        info.description = sn["description"] as? String ?? ""
        info.country = sn["country"] as? String ?? ""
        info.publishedAt = sn["publishedAt"] as? String ?? ""
        var h = sn["customUrl"] as? String ?? ""
        if h.hasPrefix("@") { h.removeFirst() }
        info.handle = h
        info.views = n("viewCount")
        info.videos = n("videoCount")
        info.hiddenSubs = (st["hiddenSubscriberCount"] as? Bool) ?? false
        info.subscribers = info.hiddenSubs ? -1 : n("subscriberCount")
        if let th = sn["thumbnails"] as? [String: Any] {
            for k in ["high", "medium", "default"] {
                if let t = th[k] as? [String: Any], let u = t["url"] as? String, !u.isEmpty {
                    info.thumb = u
                    break
                }
            }
        }
        return info
    }

    static func fetch(_ ref: ChannelRef, key: String) async throws -> ChannelInfo {
        if key.isEmpty { throw YTError("chưa có API key — vào Cài đặt để nhập key") }
        var q = ["part": "snippet,statistics"]

        if !ref.id.isEmpty {
            q["id"] = ref.id
        } else if !ref.handle.isEmpty {
            q["forHandle"] = "@" + ref.handle
        } else if !ref.username.isEmpty {
            q["forUsername"] = ref.username
        } else if !ref.videoId.isEmpty {
            let r = try await get("/videos", ["part": "snippet", "id": ref.videoId], key: key)
            guard let first = (r["items"] as? [[String: Any]])?.first,
                  let cid = (first["snippet"] as? [String: Any])?["channelId"] as? String else {
                throw YTError("không tìm thấy video này")
            }
            q["id"] = cid
        } else if !ref.custom.isEmpty {
            q["forHandle"] = "@" + ref.custom
            let r = try await get("/channels", q, key: key)
            if let first = (r["items"] as? [[String: Any]])?.first { return toInfo(first) }
            let s = try await get("/search", ["part": "snippet", "type": "channel", "q": ref.custom, "maxResults": "1"], key: key)
            guard let it = (s["items"] as? [[String: Any]])?.first,
                  let cid = (it["id"] as? [String: Any])?["channelId"] as? String else {
                throw YTError("không tìm thấy kênh này")
            }
            q = ["part": "snippet,statistics", "id": cid]
        } else {
            throw YTError("link trống")
        }

        let r = try await get("/channels", q, key: key)
        guard let first = (r["items"] as? [[String: Any]])?.first else {
            throw YTError("không tìm thấy kênh này (link sai hoặc kênh đã bị xoá)")
        }
        return toInfo(first)
    }

    /// Lấy nhiều kênh cùng lúc (tối đa 50/lần) — tiết kiệm quota.
    static func fetchBatch(ids: [String], key: String) async throws -> [String: ChannelInfo] {
        var out: [String: ChannelInfo] = [:]
        var i = 0
        while i < ids.count {
            let chunk = Array(ids[i..<min(i + 50, ids.count)])
            let r = try await get("/channels",
                                  ["part": "snippet,statistics", "id": chunk.joined(separator: ","), "maxResults": "50"],
                                  key: key)
            for it in (r["items"] as? [[String: Any]]) ?? [] {
                let info = toInfo(it)
                out[info.channelId] = info
            }
            i += 50
        }
        return out
    }
}
