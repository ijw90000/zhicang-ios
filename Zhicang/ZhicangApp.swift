import SwiftUI
@main struct ZhicangApp: App {
  @StateObject var store = Store()
  var body: some Scene { WindowGroup { RootView().environmentObject(store) } }
}
