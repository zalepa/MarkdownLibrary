//
//  Item.swift
//  MarkdownLibrary
//
//  Created by George Zalepa on 3/16/26.
//

import Foundation
import SwiftData

@Model
final class Folder {
    var name: String = ""
    var sortOrder: Int = 0
    @Relationship(deleteRule: .cascade, inverse: \Book.folder)
    var books: [Book]? = []

    init(name: String, sortOrder: Int = 0) {
        self.name = name
        self.sortOrder = sortOrder
        self.books = []
    }

    /// Convenience accessor that never returns nil.
    var booksList: [Book] {
        get { books ?? [] }
        set { books = newValue }
    }
}

@Model
final class Book {
    var title: String = ""
    var content: String = ""
    var dateAdded: Date = Date()
    var sortOrder: Int = 0
    var isDone: Bool = false
    var folder: Folder?

    init(title: String, content: String, dateAdded: Date = Date(), sortOrder: Int = 0, isDone: Bool = false, folder: Folder? = nil) {
        self.title = title
        self.content = content
        self.dateAdded = dateAdded
        self.sortOrder = sortOrder
        self.isDone = isDone
        self.folder = folder
    }
}
