import HATVModels
import TVServices

final class ContentProvider: TVTopShelfContentProvider {
    override func loadTopShelfContent() async -> (any TVTopShelfContent)? {
        let snapshot = HATVTopShelfStore.read()
        return TopShelfRenderer.makeContent(from: snapshot)
    }
}
