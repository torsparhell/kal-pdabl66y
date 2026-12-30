import SwiftUI

struct Forside: View {
    let lagret: String
    let iDag: Dag
    let onSave: (String) -> Void
    @StateObject var vm: SubscriptionViewModel

    init(lagret: String, iDag: Dag, onSave: @escaping (String) -> Void) {
        self.lagret = lagret
        self.iDag = iDag
        self.onSave = onSave
        _vm = StateObject(wrappedValue: SubscriptionViewModel())
    }
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Text("Denne måneden: \(Regler.beloep(vm.currentMonthTotal))")
                    .font(.title)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                if vm.abos.filter({ $0.stoppdato == nil }).isEmpty {
                    VStack(spacing: 20) {
                        Text("Ingen abonnementer ennå")
                        Button("Nytt abonnement") {
                            vm.showAddForm = true
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(vm.abos.filter({ $0.stoppdato == nil })) { abo in
                        HStack {
                            Text(abo.navn)
                            Spacer()
                            Text("\(Regler.minAndel(abo: abo), specifier: "%.2f") kr")
                            Text("Trekkes \(formatDate(Regler.nesteTrekk(abo: abo)))")
                            Button("Stopp \(abo.navn)") {
                                vm.stopAbo(id: abo.id)
                            }
                            .accessibilityLabel("Stopp \(abo.navn)")
                        }
                    }
                }
                
                if !vm.undoMessage.isEmpty {
                    Text(vm.undoMessage)
                        .padding()
                        .background(Color.gray.opacity(0.3))
                        .cornerRadius(10)
                        .padding()
                        .onTapGesture {
                            vm.undoStop()
                        }
                }
            }
            .navigationTitle("Abonnementene mine")
            .sheet(isPresented: $vm.showAddForm) {
                AddAboView(vm: vm)
            }
        }
    }
    
    private func formatDate(_ date: Date?) -> String {
        guard let date = date else { return "" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "no_NO")
        formatter.dateFormat = "dd. MMMM"
        return formatter.string(from: date)
    }
}

struct AddAboView: View {
    @ObservedObject var vm: SubscriptionViewModel
    @State private var navn = ""
    @State private var pris = ""
    
    var body: some View {
        NavigationView {
            Form {
                TextField("Navn", text: $navn)
                TextField("Pris", text: $pris)
                Button("Lagre abonnementet") {
                    vm.addAbo(navn: navn, prisString: pris)
                }
            }
            .navigationTitle("Nytt abonnement")
        }
    }
}
