import SwiftUI
struct Forside: View {
    @AppStorage("kopper") private var kopper = 0
    var body: some View { NavigationStack { List { Text("Kopper: \(kopper)"); Button("En kopp til", systemImage: "cup.and.saucer") { kopper += 1 } }.navigationTitle("Kaffe") } }
}
