# Full-Text Search in Records

Let application users find records by typing in a search field.

## Overview

This guide explains how to update results on screen as the application user types in a search field. In this guide, a search for incomplete words like "moby d" will find "Moby-Dick", and a search for "cote" will find "Du côté de chez Swann", regardless of case and accents.

This guide builds such a search with the [FTS5](https://www.sqlite.org/fts5.html) full-text engine. We will:

- Index the text of a database table.
- Fetch the records whose indexed words start with the words typed by the user.
- Keep the displayed results up to date as the user types, and as the database changes.

We start from a `book` table, and its `Book` record type:

```swift
struct Book: Codable {
    var id: Int64?
    var title: String
    var author: String
    var publicationYear: Int
}

extension Book: FetchableRecord, MutablePersistableRecord {
    enum Columns {
        static let title = Column(CodingKeys.title)
        static let author = Column(CodingKeys.author)
        static let publicationYear = Column(CodingKeys.publicationYear)
    }
    
    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}

migrator.registerMigration("v1") { db in
    try db.create(table: "book") { t in
        t.autoIncrementedPrimaryKey("id")
        t.column("title", .text).notNull()
        t.column("author", .text).notNull()
        t.column("publicationYear", .integer).notNull()
    }
}
```

## The Full-Text Table

To enable full-text search, we need to create a full-text table that indexes the text of the `book` table. You can extend the existing migration, or append a new one if the `book` table has already shipped on users' devices. Here we let the user search in both `title` and `author` columns:

```swift
migrator.registerMigration("bookFullText") { db in
    try db.create(virtualTable: "bookFullText", using: FTS5()) { t in
        t.synchronize(withTable: "book")
        t.tokenizer = .unicode61(diacritics: .remove)
        // The searched columns
        t.column("title")
        t.column("author")
    }
}
```

- ``FTS5TableDefinition/synchronize(withTable:)`` indexes the books that already exist, and installs SQL triggers that keep the full-text index up to date when books are inserted, updated, and deleted. The application writes to the `book` table only, and never to the full-text table.

- The ``FTS5TableDefinition/tokenizer`` defines how the indexed text matches user queries. The chosen tokenizer ignores case and diacritics in Latin script characters, so that a search for "jerome" finds documents that contain "Jérôme". Other tokenizers are described in [FTS5 Tokenizers](https://github.com/groue/GRDB.swift/blob/master/Documentation/FullTextSearch.md#fts5-tokenizers).

- The full-text columns must have the same names as the columns of the `book` table.

## The Full-Text Requests

We now want to find books that match a user query. To do so, we define the relationship between the `book` and the `bookFullText` tables, and extend the requests of books with a method that filters books matching a search pattern:

```swift
extension Book {
    /// The association to the synchronized full-text table
    static let fullText = hasOne(
        Table("bookFullText"),
        using: ForeignKey([.rowID], to: [.rowID]))
}

extension QueryInterfaceRequest<Book> {
    /// Returns a request for books whose title or author matches
    /// `pattern`.
    ///
    /// If `pattern` is nil, the returned request fetches no book.
    func filter(searchPattern pattern: FTS5Pattern?) -> Self {
        joining(required: Book.fullText.matching(pattern))
    }
}
```

From now on, we can filter books that match a user query:

```swift
let searchText = "moby d"

// Start from books sorted by title
var request = Book.order {
    $0.title.collating(.localizedStandardCompare)
}

// When the search string is a valid pattern, filter matching books
if let pattern = FTS5Pattern(matchingAllPrefixesIn: searchText) {
    request = request.filter(searchPattern: pattern)
}

// Fetch books
let books = try dbQueue.read { db in
    try request.fetchAll(db)
}
```

`FTS5Pattern(matchingAllPrefixesIn:)` returns nil when the string contains no word, such as an empty string, or a string made of punctuation only. In this case, the above sample code fetches all books.

See ``FTS5Pattern`` initializers for more patterns that you can build from user input.

## Displaying Search Results

To display search results as the user types, and keep them up to date as the database changes, use a ``ValueObservation``. Each time the search text changes, the application starts a new observation, and stops the previous one.

For example, a SwiftUI view can observe the database in a task that is restarted when the search text changes:

```swift
import GRDB
import SwiftUI

struct BookSearchView: View {
    let dbQueue: DatabaseQueue
    @State private var searchText = ""
    @State private var books: [Book] = []
    
    var body: some View {
        List(books, id: \.id) { book in
            Text(book.title)
        }
        .searchable(text: $searchText)
        .task(id: searchText) {
            await observeBooks()
        }
    }
    
    private func observeBooks() async {
        let observation = ValueObservation.tracking { [searchText] db in
            var request = Book.order {
                $0.title.collating(.localizedStandardCompare)
            }
            let pattern = FTS5Pattern(matchingAllPrefixesIn: searchText)
            if let pattern {
                request = request.filter(searchPattern: pattern)
            }
            return try request.fetchAll(db)
        }
        
        do {
            for try await books in observation.values(in: dbQueue) {
                self.books = books
            }
        } catch {
            // Handle error
        }
    }
}
```

The observation notifies fresh results whenever books are inserted, updated, or deleted.

## Changing the Searched Columns

SQLite cannot add columns to a full-text table. To search other columns, a migration must drop the full-text table, and create a new one. The new table indexes the existing books, as the first one did.

When a synchronized full-text table is dropped, its synchronization triggers must be dropped as well, with ``Database/dropFTS5SynchronizationTriggers(forTable:)``. Otherwise, the new full-text table cannot be created, and further modifications of the `book` table fail.

For example, this migration adds a `summary` column to the `book` table, and makes it searchable:

```swift
migrator.registerMigration("bookSummary") { db in
    try db.alter(table: "book") { t in
        t.add(column: "summary", .text)
    }
    
    try db.drop(table: "bookFullText")
    try db.dropFTS5SynchronizationTriggers(forTable: "bookFullText")
    
    try db.create(virtualTable: "bookFullText", using: FTS5()) { t in
        t.synchronize(withTable: "book")
        t.tokenizer = .unicode61(diacritics: .remove)
        t.column("title")
        t.column("author")
        t.column("summary")
    }
}
```

## See Also

- [Full-Text Search](https://github.com/groue/GRDB.swift/blob/master/Documentation/FullTextSearch.md)
- [Custom FTS5 Tokenizers](https://github.com/groue/GRDB.swift/blob/master/Documentation/FTS5Tokenizers.md)
- [Associations](https://github.com/groue/GRDB.swift/blob/master/Documentation/AssociationsBasics.md)
- <doc:DatabaseObservation>
