import BucketdeckCore
import SwiftUI

/// Adds a connection in two steps, service then keys, or edits one.
struct ConnectionForm: View {
  let existing: ConnectionProfile?

  @Environment(Library.self) private var library
  @Environment(\.dismiss) private var dismiss
  @State private var fields: ProviderFields
  @State private var name: String
  @State private var bucket: String
  @State private var startingPrefix: String
  @State private var addressing: AddressingStyle
  @State private var allowsChanges: Bool
  @State private var accessKeyID = ""
  @State private var secretAccessKey = ""
  @State private var sessionToken = ""
  @State private var hasChosenService: Bool
  @State private var status = Status.idle
  @State private var confirmsRemoval = false

  private enum Status: Equatable {
    case idle, working
    case worked(String)
    case failed(String)
  }

  init(profile: ConnectionProfile?) {
    existing = profile
    _fields = State(initialValue: ProviderFields(endpoint: profile?.endpoint, region: profile?.region))
    _name = State(initialValue: profile?.name ?? "")
    _bucket = State(initialValue: profile?.knownBucket ?? "")
    _startingPrefix = State(initialValue: profile?.startingPrefix ?? "")
    _addressing = State(initialValue: profile?.addressingStyle ?? .automatic)
    _allowsChanges = State(initialValue: profile?.allowsChanges ?? false)
    _hasChosenService = State(initialValue: profile != nil)
  }

  var body: some View {
    NavigationStack {
      services
        .navigationTitle("Where are your files?")
        .toolbar { close }
        .navigationDestination(isPresented: $hasChosenService) { form }
    }
    .interactiveDismissDisabled(!accessKeyID.isEmpty || status == .working)
  }

  private var close: some ToolbarContent {
    ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
  }

  private var services: some View {
    ScrollView {
      LazyVStack(spacing: 10) {
        ForEach(ProviderPreset.allCases) { provider in
          Button {
            fields.select(provider)
            status = .idle
            hasChosenService = true
          } label: {
            HStack(spacing: 16) {
              ProviderBadge(provider: provider, size: 44)
              VStack(alignment: .leading, spacing: 2) {
                Text(provider.title).font(.headline)
                if provider == .other {
                  Text("MinIO, Garage, SeaweedFS, Ceph…").font(.subheadline).foregroundStyle(.secondary)
                }
              }
              .frame(maxWidth: .infinity, alignment: .leading)
              Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(.fill.tertiary, in: .rect(cornerRadius: 22, style: .continuous))
            .contentShape(.rect)
          }
          .buttonStyle(.plain)
        }
      }
      .padding()
      .frame(maxWidth: 560)
      .frame(maxWidth: .infinity)
    }
  }

  private var form: some View {
    Form {
      Section {
        LabeledContent("Name") {
          TextField("Name", text: $name, prompt: Text(defaultName))
            .textInputAutocapitalization(.words).multilineTextAlignment(.trailing)
        }
      }
      if existing?.isDemo != true {
        Section {
          field("Access key ID", $accessKeyID, prompt: "AKIA…")
          LabeledContent("Secret access key") {
            SecureField("Secret access key", text: $secretAccessKey, prompt: Text("Required"))
              .multilineTextAlignment(.trailing)
          }
          field("Session token", $sessionToken, prompt: "Optional")
        } header: {
          HStack {
            Text("Keys")
            Spacer()
            // Typing a 40-character secret on a phone is no fun; one tap fills everything that was copied.
            PasteButton(payloadType: String.self) { texts in paste(texts.joined(separator: "\n")) }
              .buttonBorderShape(.capsule).controlSize(.small).textCase(nil)
          }
        } footer: {
          VStack(alignment: .leading, spacing: 8) {
            Text(
              existing == nil
                ? "Kept in this device’s Keychain and sent only to your storage service."
                : "Leave these empty to keep the saved keys.")
            if let guide = fields.provider.keysPage {
              Link("How to create keys for \(fields.provider.title)", destination: guide)
            }
          }
        }
        Section {
          if fields.provider == .cloudflareR2 { field("Account ID", $fields.accountID, prompt: "Required") }
          field("Region", $fields.region)
          field("Endpoint", $fields.endpoint).keyboardType(.URL)
        } header: {
          Text("Server")
        } footer: {
          if let hint = fields.provider.regionHint { Text(hint) }
        }
        .onChange(of: fields.region) { fields.refreshEndpoint() }
        .onChange(of: fields.accountID) { fields.refreshEndpoint() }
        Section {
          field("Bucket", $bucket, prompt: "All buckets")
          field("Starting folder", $startingPrefix, prompt: "None")
          Picker("Addressing", selection: $addressing) {
            Text("Automatic").tag(AddressingStyle.automatic)
            Text("Path").tag(AddressingStyle.path)
            Text("Virtual host").tag(AddressingStyle.virtualHost)
          }
        } header: {
          Text("Optional")
        } footer: {
          Text("Name a bucket if your keys may not list all of them.")
        }
      }
      Section {
        Toggle("Allow changes", isOn: $allowsChanges)
      } footer: {
        Text(
          "Off: files can be opened and shared, never changed. Turn it on to upload, rename, move and delete."
        )
      }
      if case .worked(let text) = status {
        Label(text, systemImage: "checkmark.circle.fill").foregroundStyle(.primary, .green)
      }
      if existing?.isDemo != true {
        Section { Button("Test Connection") { Task { await test() } }.disabled(status == .working) }
      }
      if existing != nil {
        Section {
          Button("Remove Connection", role: .destructive) { confirmsRemoval = true }
            .confirmationDialog(
              "Remove “\(name)”?", isPresented: $confirmsRemoval, titleVisibility: .visible
            ) {
              Button("Remove", role: .destructive) { Task { await remove() } }
            } message: {
              Text("Its keys are deleted from this device. Your files stay where they are.")
            }
        }
      }
    }
    .alert(
      "This connection isn’t ready",
      isPresented: Binding(get: { problem != nil }, set: { if !$0 { status = .idle } }),
      presenting: problem
    ) { _ in
    } message: {
      Text($0)
    }
    .navigationTitle(existing?.name ?? fields.provider.title)
    .navigationBarTitleDisplayMode(.inline)
    .navigationBarBackButtonHidden(existing != nil)
    .toolbar {
      if existing != nil { close }
      ToolbarItem(placement: .confirmationAction) {
        if status == .working {
          ProgressView()
        } else {
          Button("Save", systemImage: "checkmark") { Task { await save() } }
        }
      }
    }
  }

  private var problem: String? { if case .failed(let text) = status { text } else { nil } }

  /// A server of your own goes by its address.
  private var defaultName: String {
    fields.provider == .other
      ? URL(string: fields.endpoint)?.host() ?? fields.provider.title : fields.provider.title
  }

  private func field(_ title: String, _ text: Binding<String>, prompt: String = "") -> some View {
    LabeledContent(title) {
      TextField(title, text: text, prompt: Text(prompt))
        .autocorrectionDisabled().textInputAutocapitalization(.never).multilineTextAlignment(.trailing)
    }
  }

  private func paste(_ text: String) {
    guard let keys = PastedKeys(text) else {
      withAnimation { status = .failed("There are no access keys in what you copied.") }
      return
    }
    withAnimation {
      status = .idle
      accessKeyID = keys.accessKeyID
      secretAccessKey = keys.secretAccessKey
      sessionToken = keys.sessionToken ?? ""
      if let endpoint = keys.endpoint { fields.endpoint = endpoint }
      if let region = keys.region { fields.region = region }
    }
  }

  /// The connection and keys as entered; reports the first thing that is missing and returns nil.
  private func entered() async -> (ConnectionProfile, S3Credentials?)? {
    func trimmed(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    func fail(_ text: String) -> (ConnectionProfile, S3Credentials?)? {
      withAnimation { status = .failed(text) }
      return nil
    }
    if let existing, existing.isDemo {
      var profile = existing
      profile.name = trimmed(name).isEmpty ? existing.name : trimmed(name)
      profile.allowsChanges = allowsChanges
      return (profile, nil)
    }
    let endpointText = trimmed(fields.endpoint)
    if fields.provider == .cloudflareR2, trimmed(fields.accountID).isEmpty, endpointText == "https://" {
      return fail("Enter your Cloudflare account ID.")
    }
    if let problem = S3Endpoint.problem(in: endpointText) { return fail(problem) }
    guard let endpoint = try? S3Endpoint(endpointText) else { return nil }
    let region = trimmed(fields.region)
    if region.isEmpty { return fail("Enter a region, such as us-east-1.") }
    let bucket = trimmed(bucket)
    if !bucket.isEmpty, (try? S3Location(bucket: bucket)) == nil {
      return fail("Enter only the bucket name, without s3:// or slashes.")
    }
    let profile = ConnectionProfile(
      id: existing?.id ?? UUID(), name: trimmed(name).isEmpty ? defaultName : trimmed(name),
      endpoint: endpoint, region: region, addressingStyle: addressing,
      knownBucket: bucket.isEmpty ? nil : bucket,
      startingPrefix: startingPrefix, credentialReference: existing?.credentialReference ?? UUID(),
      favorites: existing?.favorites ?? [], allowsChanges: allowsChanges)
    if let problem = profile.addressingProblem(bucket: bucket) { return fail(problem) }
    let (id, secret) = (trimmed(accessKeyID), trimmed(secretAccessKey))
    if let existing, id.isEmpty, secret.isEmpty {
      do { return (profile, try await library.app.credentials(for: existing)) } catch {
        return fail(AppModel.failure(for: error).message)
      }
    }
    if id.isEmpty { return fail("Enter an access key ID.") }
    if secret.isEmpty { return fail("Enter a secret access key.") }
    let token = trimmed(sessionToken)
    return (
      profile,
      S3Credentials(accessKeyID: id, secretAccessKey: secret, sessionToken: token.isEmpty ? nil : token)
    )
  }

  private func test() async {
    status = .working
    guard case (let profile, let credentials?)? = await entered() else { return }
    do {
      status = .worked(try await library.app.test(profile: profile, credentials: credentials))
    } catch {
      status = .failed(AppModel.failure(for: error).message)
    }
  }

  private func save() async {
    status = .working
    guard case (let profile, let credentials)? = await entered() else { return }
    do {
      try await library.app.save(profile, credentials: credentials)
      dismiss()
      await library.refresh(profile)
    } catch {
      status = .failed(AppModel.failure(for: error).message)
    }
  }

  private func remove() async {
    guard let existing else { return }
    do {
      try await library.remove(existing)
      dismiss()
    } catch {
      status = .failed(AppModel.failure(for: error).message)
    }
  }
}
