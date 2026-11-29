// Bottega, modified from Droppy Code. Droppy Code by Jordy Spruit (Droppy), https://getdroppycode.app. GNU AGPL v3 with additional terms, see LICENSE.

@main
enum Launch {
    static func main() {
        // Made first, so that it is the application object everything after this gets.
        _ = WorkshopApplication.shared
        WorkshopApp.main()
    }
}
