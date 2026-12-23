import BucketdeckCore
import SwiftUI

/// Walks the bucket's folders to choose where files go.
struct MoveSheet: View {
  let rows: [BrowserRow]
  let target: InsightTarget
  let done: () -> Void
  @Environment(AppModel.self) private var app
  @Environment(TransferCenter.self) private var transfers
  @Environment(\.dismiss) private var dismiss
  @State private var path: [InsightTarget] = []

  var body: some View {
    NavigationStack(path: $path) {
      if let root = try? S3Location(bucket: target.location.bucket) {
        choice(InsightTarget(profileID: target.profileID, location: root))
          .navigationDestination(for: InsightTarget.self) { choice($0) }
      }
    }
    .onAppear {
      // Starts one folder up from the files, with the way to the bucket already behind it.
      path = sequence(first: target.location) { $0.parent }.dropFirst().filter { !$0.prefix.isEmpty }
        .reversed()
        .map { InsightTarget(profileID: target.profileID, location: $0) }
    }
  }

  private func choice(_ place: InsightTarget) -> some View {
    FolderChoice(
      target: place, app: app,
      subtitle: "Move \(rows.count == 1 ? rows[0].name : countLabel(rows.count, "item"))", verb: "Move Here",
      hidden: Set(rows.map(\.fullKey)),
      isAllowed: ObjectChanges.moveProblem(rows, to: place.location.prefix) == nil
    ) {
      transfers.move(rows, in: target, to: place.location.prefix)
      dismiss()
      done()
    }
  }
}

/// Files that came from another app, on their way into a bucket.
struct UploadSheet: View {
  @Binding var files: [URL]
  @Environment(Library.self) private var library
  @Environment(TransferCenter.self) private var transfers

  var body: some View {
    let profiles = library.app.profiles.filter(\.allowsChanges)
    NavigationStack {
      List {
        ForEach(profiles) { profile in
          Section(profile.name) {
            ForEach(library.places(profile), id: \.self) { place in
              NavigationLink(value: place) {
                Label {
                  VStack(alignment: .leading, spacing: 1) {
                    Text(place.location.displayName)
                    if !place.location.prefix.isEmpty {
                      Text(place.location.bucket).font(.footnote).foregroundStyle(.secondary)
                    }
                  }
                } icon: {
                  Image(systemName: place.location.prefix.isEmpty ? "shippingbox.fill" : "folder.fill")
                    .foregroundStyle(BucketHue(place.location.bucket).color)
                }
              }
            }
          }
        }
      }
      .overlay {
        if profiles.isEmpty {
          ContentUnavailableView(
            "Nowhere to upload yet", systemImage: "tray.and.arrow.up",
            description: Text("Add a connection and turn on Allow Changes for it."))
        }
      }
      .navigationTitle("Upload")
      .navigationSubtitle(files.count == 1 ? files[0].lastPathComponent : countLabel(files.count, "file"))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Close", systemImage: "xmark") {
            TransferCenter.removeCopies(files)
            files = []
          }
        }
      }
      .navigationDestination(for: InsightTarget.self) { place in
        FolderChoice(
          target: place, app: library.app,
          subtitle: files.count == 1 ? files[0].lastPathComponent : countLabel(files.count, "file"),
          verb: "Upload Here"
        ) {
          transfers.upload(files, into: place)
          files = []
        }
      }
    }
    .presentationDetents([.medium, .large])
  }
}

private struct FolderChoice: View {
  let subtitle: String
  let verb: String
  let hidden: Set<String>
  let isAllowed: Bool
  let choose: () -> Void
  @Environment(TransferCenter.self) private var transfers
  @Environment(\.dismiss) private var dismiss
  @State private var model: FolderModel
  @State private var createsFolder = false
  @State private var newName = ""

  init(
    target: InsightTarget, app: AppModel, subtitle: String, verb: String, hidden: Set<String> = [],
    isAllowed: Bool = true, choose: @escaping () -> Void
  ) {
    self.subtitle = subtitle
    self.verb = verb
    self.hidden = hidden
    self.isAllowed = isAllowed
    self.choose = choose
    _model = State(initialValue: FolderModel(target: target, app: app))
  }

  var body: some View {
    let folders = model.rows(sort: .name).folders.filter { !hidden.contains($0.fullKey) }
    List {
      if let problem = model.problem { ProblemView(failure: problem).listRowInsets(EdgeInsets()) }
      ForEach(folders) { row in
        if let folder = model.folder(row.fullKey) {
          NavigationLink(value: folder) {
            Label {
              Text(row.name)
            } icon: {
              Image(systemName: "folder.fill").foregroundStyle(BucketHue(model.target.location.bucket).color)
            }
          }
        }
      }
      if model.session.nextToken != nil {
        ProgressView().onAppear { model.session.loadNextPage() }
          .id(model.session.objects.count + model.session.prefixes.count)
      }
    }
    .overlay {
      if model.isLoadingFirstPage {
        ProgressView()
      } else if folders.isEmpty, model.problem == nil {
        ContentUnavailableView(
          "No folders in here", systemImage: "folder",
          description: Text("Put the files here, or make a new folder first."))
      }
    }
    .navigationTitle(model.target.location.displayName)
    .navigationSubtitle(subtitle)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .bottomBar) {
        Button("New Folder", systemImage: "folder.badge.plus") {
          newName = ""
          createsFolder = true
        }
      }
      ToolbarSpacer(.flexible, placement: .bottomBar)
      ToolbarItem(placement: .bottomBar) {
        Button(verb, action: choose).buttonStyle(.glassProminent).disabled(!isAllowed)
      }
    }
    .alert("New Folder", isPresented: $createsFolder) {
      TextField("Name", text: $newName)
        .autocorrectionDisabled().textInputAutocapitalization(.never)
      Button("Create") { transfers.createFolder(newName, in: model.target) }
        .disabled(ObjectChanges.nameProblem(newName) != nil)
      Button("Cancel", role: .cancel) {}
    }
    .task { if model.source == nil { await model.load() } }
    .onChange(of: transfers.changes) { Task { await model.load() } }
  }
}
