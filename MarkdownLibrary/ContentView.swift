//
//  ContentView.swift
//  MarkdownLibrary
//
//  Created by George Zalepa on 3/16/26.
//

import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Book.sortOrder) private var allBooks: [Book]
    @Query(sort: \Folder.sortOrder) private var folders: [Folder]

    @State private var selectedBook: Book?
    @State private var isImporting = false
    @State private var importTargetFolder: Folder?
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic

    // Rename state
    @State private var bookBeingRenamed: Book?
    @State private var folderBeingRenamed: Folder?
    @State private var renameText = ""

    // New folder state
    @State private var isCreatingFolder = false
    @State private var newFolderName = ""

    // Folder expansion state (keyed by folder's persistent model ID)
    @State private var expandedFolders: Set<PersistentIdentifier> = []

    // Font preference: true = serif, false = sans-serif
    @AppStorage("useSerifFont") private var useSerifFont = true

    // Text size (base body size in points, default 17 which is iOS/macOS body)
    @AppStorage("textSize") private var textSize: Double = 17

    // Inspector (Table of Contents) state
    @State private var showInspector = false
    @State private var scrollTarget: Int?

    /// Books not assigned to any folder.
    private var unfolderedBooks: [Book] {
        allBooks.filter { $0.folder == nil }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebar
        } detail: {
            detailPane
        }
        .fileImporter(
            isPresented: $isImporting,
            allowedContentTypes: [UTType.plainText, UTType(filenameExtension: "md") ?? .plainText],
            allowsMultipleSelection: true
        ) { result in
            handleImport(result, into: importTargetFolder)
            importTargetFolder = nil
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        List(selection: $selectedBook) {
            // Folders
            ForEach(folders) { folder in
                folderSection(folder)
            }

            // Unfoldered books
            Section {
                ForEach(unfolderedBooks) { book in
                    bookRow(book)
                }
                .onMove { from, to in
                    moveBooks(from: from, to: to, in: nil)
                }
            } header: {
                Text("Unsorted")
                    .onDrop(of: [.utf8PlainText], isTargeted: nil) { providers in
                        handleDrop(providers: providers, into: nil)
                    }
            }
        }
        .navigationTitle("Library")
#if os(macOS)
        .navigationSplitViewColumnWidth(min: 220, ideal: 260)
#endif
        .toolbar {
#if os(iOS)
            ToolbarItem(placement: .navigationBarTrailing) {
                EditButton()
            }
#endif
            ToolbarItem {
                Menu {
                    Button {
                        importTargetFolder = nil
                        isImporting = true
                    } label: {
                        Label("Import File", systemImage: "doc.badge.plus")
                    }
                    Button {
                        newFolderName = ""
                        isCreatingFolder = true
                    } label: {
                        Label("New Folder", systemImage: "folder.badge.plus")
                    }
                } label: {
                    Label("Add", systemImage: "plus")
                }
            }
        }
        // Rename book alert
        .alert("Rename Book", isPresented: Binding(
            get: { bookBeingRenamed != nil },
            set: { if !$0 { bookBeingRenamed = nil } }
        )) {
            TextField("Title", text: $renameText)
            Button("Cancel", role: .cancel) {
                bookBeingRenamed = nil
            }
            Button("Rename") {
                if let book = bookBeingRenamed, !renameText.trimmingCharacters(in: .whitespaces).isEmpty {
                    book.title = renameText.trimmingCharacters(in: .whitespaces)
                }
                bookBeingRenamed = nil
            }
        } message: {
            Text("Enter a new name for this book.")
        }
        // Rename folder alert
        .alert("Rename Folder", isPresented: Binding(
            get: { folderBeingRenamed != nil },
            set: { if !$0 { folderBeingRenamed = nil } }
        )) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) {
                folderBeingRenamed = nil
            }
            Button("Rename") {
                if let folder = folderBeingRenamed, !renameText.trimmingCharacters(in: .whitespaces).isEmpty {
                    folder.name = renameText.trimmingCharacters(in: .whitespaces)
                }
                folderBeingRenamed = nil
            }
        } message: {
            Text("Enter a new name for this folder.")
        }
        // New folder alert
        .alert("New Folder", isPresented: $isCreatingFolder) {
            TextField("Folder Name", text: $newFolderName)
            Button("Cancel", role: .cancel) { }
            Button("Create") {
                let trimmed = newFolderName.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { return }
                let folder = Folder(name: trimmed, sortOrder: folders.count)
                withAnimation {
                    modelContext.insert(folder)
                }
                // Auto-expand new folders
                expandedFolders.insert(folder.persistentModelID)
            }
        } message: {
            Text("Enter a name for the new folder.")
        }
        .onAppear {
            // Start with all folders expanded
            for folder in folders {
                expandedFolders.insert(folder.persistentModelID)
            }
        }
        .overlay {
            if allBooks.isEmpty && folders.isEmpty {
                ContentUnavailableView {
                    Label("No Books", systemImage: "book.closed")
                } description: {
                    Text("Import Markdown files to start your library.")
                } actions: {
                    Button("Import File") {
                        importTargetFolder = nil
                        isImporting = true
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    // MARK: - Folder Section

    private func isExpanded(_ folder: Folder) -> Binding<Bool> {
        Binding(
            get: { expandedFolders.contains(folder.persistentModelID) },
            set: { isExpanded in
                if isExpanded {
                    expandedFolders.insert(folder.persistentModelID)
                } else {
                    expandedFolders.remove(folder.persistentModelID)
                }
            }
        )
    }

    @ViewBuilder
    private func folderSection(_ folder: Folder) -> some View {
        let sortedBooks = folder.booksList.sorted { $0.sortOrder < $1.sortOrder }
        Section(isExpanded: isExpanded(folder)) {
            ForEach(sortedBooks) { book in
                bookRow(book)
            }
            .onMove { from, to in
                moveBooks(from: from, to: to, in: folder)
            }
        } header: {
            HStack {
                Label(folder.name, systemImage: "folder")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(folder.booksList.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .onDrop(of: [.utf8PlainText], isTargeted: nil) { providers in
                handleDrop(providers: providers, into: folder)
            }
            .contextMenu {
                Button {
                    renameText = folder.name
                    folderBeingRenamed = folder
                } label: {
                    Label("Rename", systemImage: "pencil")
                }
                Button {
                    importTargetFolder = folder
                    isImporting = true
                } label: {
                    Label("Import Into Folder", systemImage: "doc.badge.plus")
                }
                Divider()
                Button(role: .destructive) {
                    withAnimation {
                        // Move books out of folder before deleting
                        for book in folder.booksList {
                            book.folder = nil
                            book.sortOrder = unfolderedBooks.count
                        }
                        modelContext.delete(folder)
                    }
                } label: {
                    Label("Delete Folder", systemImage: "trash")
                }
            }
        }
    }

    // MARK: - Book Row

    private func bookRow(_ book: Book) -> some View {
        NavigationLink(value: book) {
            HStack(spacing: 8) {
                Button {
                    withAnimation {
                        book.isDone.toggle()
                    }
                } label: {
                    Image(systemName: book.isDone ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(book.isDone ? .green : .secondary)
                        .imageScale(.medium)
                }
                .buttonStyle(.plain)

                VStack(alignment: .leading, spacing: 4) {
                    Text(book.title)
                        .font(.headline)
                        .lineLimit(1)
                    Text(book.dateAdded, format: .dateTime.month(.abbreviated).day().year())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .opacity(book.isDone ? 0.5 : 1.0)
            }
            .padding(.vertical, 4)
        }
        .onDrag {
            bookItemProvider(for: book)
        }
        .contextMenu {
            Button {
                withAnimation {
                    book.isDone.toggle()
                }
            } label: {
                Label(book.isDone ? "Mark as Unread" : "Mark as Done", systemImage: book.isDone ? "book" : "checkmark.circle")
            }

            Button {
                renameText = book.title
                bookBeingRenamed = book
            } label: {
                Label("Rename", systemImage: "pencil")
            }

            // Move to folder submenu
            if !folders.isEmpty || book.folder != nil {
                Menu("Move to") {
                    if book.folder != nil {
                        Button {
                            withAnimation {
                                book.folder = nil
                                book.sortOrder = unfolderedBooks.count
                            }
                        } label: {
                            Label("Unsorted", systemImage: "tray")
                        }
                    }
                    ForEach(folders) { folder in
                        if folder != book.folder {
                            Button {
                                withAnimation {
                                    book.sortOrder = folder.booksList.count
                                    book.folder = folder
                                }
                            } label: {
                                Label(folder.name, systemImage: "folder")
                            }
                        }
                    }
                }
            }

            Divider()

            Button(role: .destructive) {
                withAnimation {
                    if selectedBook == book {
                        selectedBook = nil
                    }
                    modelContext.delete(book)
                }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    // MARK: - Detail Pane

    @ViewBuilder
    private var detailPane: some View {
        if let book = selectedBook {
            MarkdownRendererView(markdown: book.content, useSerif: useSerifFont, textSize: textSize, scrollTarget: $scrollTarget)
                .navigationTitle(book.title)
#if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
#endif
                .textSelection(.enabled)
                .toolbar {
                    ToolbarItem(placement: .automatic) {
                        Button {
                            showInspector.toggle()
                        } label: {
                            Label("Table of Contents", systemImage: "list.bullet")
                        }
                        .help("Toggle Table of Contents")
                    }
                    ToolbarItem(placement: .automatic) {
                        Button {
                            useSerifFont.toggle()
                        } label: {
                            Label(
                                useSerifFont ? "Sans-Serif" : "Serif",
                                systemImage: useSerifFont ? "textformat" : "textformat.alt"
                            )
                        }
                        .help(useSerifFont ? "Switch to sans-serif" : "Switch to serif")
                    }
                    ToolbarItem(placement: .automatic) {
                        Button {
                            textSize = max(12, textSize - 1)
                        } label: {
                            Label("Decrease Text Size", systemImage: "textformat.size.smaller")
                        }
                        .help("Decrease text size")
                    }
                    ToolbarItem(placement: .automatic) {
                        Button {
                            textSize = min(28, textSize + 1)
                        } label: {
                            Label("Increase Text Size", systemImage: "textformat.size.larger")
                        }
                        .help("Increase text size")
                    }
                }
                .inspector(isPresented: $showInspector) {
                    TableOfContentsView(
                        headings: MarkdownParser.headings(from: book.content),
                        scrollTarget: $scrollTarget
                    )
                    .inspectorColumnWidth(min: 180, ideal: 220, max: 320)
                }
        } else {
            ContentUnavailableView {
                Label("No Selection", systemImage: "book.pages")
            } description: {
                Text("Select a book from the library or import a Markdown file.")
            }
        }
    }

    // MARK: - Import

    private func handleImport(_ result: Result<[URL], Error>, into folder: Folder?) {
        switch result {
        case .success(let urls):
            let existingCount = folder?.booksList.count ?? unfolderedBooks.count
            for (index, url) in urls.enumerated() {
                guard url.startAccessingSecurityScopedResource() else { continue }
                defer { url.stopAccessingSecurityScopedResource() }

                do {
                    let content = try String(contentsOf: url, encoding: .utf8)
                    let title = url.deletingPathExtension().lastPathComponent
                    let book = Book(
                        title: title,
                        content: content,
                        sortOrder: existingCount + index,
                        folder: folder
                    )
                    withAnimation {
                        modelContext.insert(book)
                    }
                } catch {
                    print("Failed to read file: \(error.localizedDescription)")
                }
            }
        case .failure(let error):
            print("Import failed: \(error.localizedDescription)")
        }
    }

    // MARK: - Drag & Drop

    /// Creates an NSItemProvider carrying the book's PersistentIdentifier as a plain-text JSON string.
    private func bookItemProvider(for book: Book) -> NSItemProvider {
        let encoder = JSONEncoder()
        let idString = (try? encoder.encode(book.persistentModelID)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        return NSItemProvider(object: idString as NSString)
    }

    /// Resolves a PersistentIdentifier from a JSON string.
    private func book(from idString: String) -> Book? {
        guard let data = idString.data(using: .utf8),
              let id = try? JSONDecoder().decode(PersistentIdentifier.self, from: data) else { return nil }
        return modelContext.model(for: id) as? Book
    }

    private func handleDrop(providers: [NSItemProvider], into folder: Folder?) -> Bool {
        for provider in providers {
            _ = provider.loadObject(ofClass: NSString.self) { string, _ in
                guard let idString = string as? String else { return }
                DispatchQueue.main.async {
                    guard let book = self.book(from: idString) else { return }
                    if book.folder == folder { return }
                    withAnimation {
                        book.sortOrder = folder?.booksList.count ?? unfolderedBooks.count
                        book.folder = folder
                    }
                }
            }
        }
        return true
    }

    // MARK: - Reordering

    private func moveBooks(from source: IndexSet, to destination: Int, in folder: Folder?) {
        var books: [Book]
        if let folder {
            books = folder.booksList.sorted { $0.sortOrder < $1.sortOrder }
        } else {
            books = unfolderedBooks
        }

        books.move(fromOffsets: source, toOffset: destination)

        for (index, book) in books.enumerated() {
            book.sortOrder = index
        }
    }
}

// MARK: - Table of Contents

struct TableOfContentsView: View {
    let headings: [(index: Int, level: Int, text: String)]
    @Binding var scrollTarget: Int?

    var body: some View {
        List {
            ForEach(headings, id: \.index) { entry in
                Button {
                    scrollTarget = entry.index
                } label: {
                    Text(entry.text)
                        .font(fontForLevel(entry.level))
                        .lineLimit(2)
                        .foregroundStyle(.primary)
                }
                .buttonStyle(.plain)
                .padding(.leading, CGFloat((entry.level - 1) * 12))
            }
        }
        .navigationTitle("Contents")
        .listStyle(.sidebar)
        .overlay {
            if headings.isEmpty {
                ContentUnavailableView {
                    Label("No Headings", systemImage: "list.bullet")
                } description: {
                    Text("This document has no headings.")
                }
            }
        }
    }

    private func fontForLevel(_ level: Int) -> Font {
        switch level {
        case 1: .headline
        case 2: .subheadline
        default: .caption
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Book.self, Folder.self], inMemory: true)
}
