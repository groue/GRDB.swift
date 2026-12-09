import XCTest
import GRDB

private struct A: TableRecord, FetchableRecord, Decodable, Equatable {
    var cola1: Int64
    var cola2: String
}
private struct B: TableRecord, FetchableRecord, Decodable, Equatable, Hashable {
    var colb1: Int64
    var colb2: Int64?
    var colb3: String
}
private struct C: TableRecord, FetchableRecord, Decodable, Equatable {
    var colc1: Int64
    var colc2: Int64
}
private struct D: TableRecord, FetchableRecord, Decodable, Equatable {
    var cold1: Int64
    var cold2: Int64?
    var cold3: String
}

class AssociationPrefetchingCodableRecordTests: GRDBTestCase {
    override func setup(_ dbWriter: some DatabaseWriter) throws {
        try dbWriter.write { db in
            try db.create(table: "a") { t in
                t.autoIncrementedPrimaryKey("cola1")
                t.column("cola2", .text)
            }
            try db.create(table: "b") { t in
                t.autoIncrementedPrimaryKey("colb1")
                t.column("colb2", .integer).references("a")
                t.column("colb3", .text)
            }
            try db.create(table: "c") { t in
                t.autoIncrementedPrimaryKey("colc1")
                t.column("colc2", .integer).references("a")
            }
            try db.create(table: "d") { t in
                t.autoIncrementedPrimaryKey("cold1")
                t.column("cold2", .integer).references("c")
                t.column("cold3", .text)
            }
            try db.execute(
                sql: """
                    INSERT INTO a (cola1, cola2) VALUES (?, ?);
                    INSERT INTO a (cola1, cola2) VALUES (?, ?);
                    INSERT INTO a (cola1, cola2) VALUES (?, ?);
                    INSERT INTO b (colb1, colb2, colb3) VALUES (?, ?, ?);
                    INSERT INTO b (colb1, colb2, colb3) VALUES (?, ?, ?);
                    INSERT INTO b (colb1, colb2, colb3) VALUES (?, ?, ?);
                    INSERT INTO b (colb1, colb2, colb3) VALUES (?, ?, ?);
                    INSERT INTO c (colc1, colc2) VALUES (?, ?);
                    INSERT INTO c (colc1, colc2) VALUES (?, ?);
                    INSERT INTO c (colc1, colc2) VALUES (?, ?);
                    INSERT INTO d (cold1, cold2, cold3) VALUES (?, ?, ?);
                    INSERT INTO d (cold1, cold2, cold3) VALUES (?, ?, ?);
                    INSERT INTO d (cold1, cold2, cold3) VALUES (?, ?, ?);
                    INSERT INTO d (cold1, cold2, cold3) VALUES (?, ?, ?);
                    INSERT INTO d (cold1, cold2, cold3) VALUES (?, ?, ?);
                    """,
                arguments: [
                    1, "a1",
                    2, "a2",
                    3, "a3",
                    4, 1, "b1",
                    5, 1, "b2",
                    6, 2, "b3",
                    14, nil, "b4",
                    7, 1,
                    8, 2,
                    9, 2,
                    10, 7, "d1",
                    11, 8, "d2",
                    12, 8, "d3",
                    13, 9, "d4",
                    14, nil, "d5",
                ])
        }
    }
    
    func testMissingIncludingAllHasMany() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.read { db in
            let request = A.orderByPrimaryKey()
            
            do {
                struct Record: FetchableRecord, Decodable, Equatable {
                    var a: A
                    var bs: [B]? // Support for missing association
                }
                
                // Record.fetchAll
                do {
                    let records = try Record.fetchAll(db, request)
                    try XCTAssertEqual(records, [
                        Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            bs: nil),
                        Record(
                            a: A(row: ["cola1": 2, "cola2": "a2"]),
                            bs: nil),
                        Record(
                            a: A(row: ["cola1": 3, "cola2": "a3"]),
                            bs: nil),
                    ])
                }
                
                // Record.fetchOne
                do {
                    let record = try Record.fetchOne(db, request)!
                    try XCTAssertEqual(record, Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        bs: nil))
                }
            }
            
            // Test container.decodeNil
            do {
                struct Record: FetchableRecord, Decodable, Equatable {
                    var a: A
                    var bs: [B]? // Support for missing association
                    
                    init(a: A, bs: [B]?) {
                        self.a = a
                        self.bs = bs
                    }
                    
                    enum CodingKeys: CodingKey { case a, bs }
                    init(from decoder: Decoder) throws {
                        let container = try decoder.container(keyedBy: CodingKeys.self)
                        a = try container.decode(A.self, forKey: .a)
                        if try container.decodeNil(forKey: .bs) {
                            bs = nil
                        } else {
                            bs = []
                        }
                    }
                }
                
                // Record.fetchAll
                do {
                    let records = try Record.fetchAll(db, request)
                    try XCTAssertEqual(records, [
                        Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            bs: nil),
                        Record(
                            a: A(row: ["cola1": 2, "cola2": "a2"]),
                            bs: nil),
                        Record(
                            a: A(row: ["cola1": 3, "cola2": "a3"]),
                            bs: nil),
                    ])
                }
                
                // Record.fetchOne
                do {
                    let record = try Record.fetchOne(db, request)!
                    try XCTAssertEqual(record, Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        bs: nil))
                }
            }        }
    }

    func testIncludingAllHasMany() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.read { db in
            // Plain request
            do {
                let request = A
                    .including(all: A
                        .hasMany(B.self)
                        .orderByPrimaryKey())
                    .orderByPrimaryKey()
                
                // Array
                do {
                    struct Record: FetchableRecord, Decodable, Equatable {
                        var a: A
                        var bs: [B]
                    }
                    
                    // Record.fetchAll
                    do {
                        let records = try Record.fetchAll(db, request)
                        try XCTAssertEqual(records, [
                            Record(
                                a: A(row: ["cola1": 1, "cola2": "a1"]),
                                bs: [
                                    B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                                    B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                                ]),
                            Record(
                                a: A(row: ["cola1": 2, "cola2": "a2"]),
                                bs: [
                                    B(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                                ]),
                            Record(
                                a: A(row: ["cola1": 3, "cola2": "a3"]),
                                bs: []),
                            ])
                    }
                    
                    // Record.fetchOne
                    do {
                        let record = try Record.fetchOne(db, request)!
                        try XCTAssertEqual(record, Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            bs: [
                                B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                                B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                            ]))
                    }
                }
                
                // ContiguousArray
                do {
                    struct Record: FetchableRecord, Decodable, Equatable {
                        var a: A
                        var bs: ContiguousArray<B>
                    }
                    
                    // Record.fetchAll
                    do {
                        let records = try Record.fetchAll(db, request)
                        try XCTAssertEqual(records, [
                            Record(
                                a: A(row: ["cola1": 1, "cola2": "a1"]),
                                bs: [
                                    B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                                    B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                                ]),
                            Record(
                                a: A(row: ["cola1": 2, "cola2": "a2"]),
                                bs: [
                                    B(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                                ]),
                            Record(
                                a: A(row: ["cola1": 3, "cola2": "a3"]),
                                bs: []),
                            ])
                    }
                    
                    // Record.fetchOne
                    do {
                        let record = try Record.fetchOne(db, request)!
                        try XCTAssertEqual(record, Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            bs: [
                                B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                                B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                            ]))
                    }
                }

                // Set
                do {
                    struct Record: FetchableRecord, Decodable, Equatable {
                        var a: A
                        var bs: Set<B>
                    }
                    
                    // Record.fetchAll
                    do {
                        let records = try Record.fetchAll(db, request)
                        try XCTAssertEqual(records, [
                            Record(
                                a: A(row: ["cola1": 1, "cola2": "a1"]),
                                bs: [
                                    B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                                    B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                                ]),
                            Record(
                                a: A(row: ["cola1": 2, "cola2": "a2"]),
                                bs: [
                                    B(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                                ]),
                            Record(
                                a: A(row: ["cola1": 3, "cola2": "a3"]),
                                bs: []),
                            ])
                    }
                    
                    // Record.fetchOne
                    do {
                        let record = try Record.fetchOne(db, request)!
                        try XCTAssertEqual(record, Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            bs: [
                                B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                                B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                            ]))
                    }
                }
                
                // Test container.decodeNil
                do {
                    struct Record: FetchableRecord, Decodable, Equatable {
                        var a: A
                        var bs: [B]
                        
                        init(a: A, bs: [B]) {
                            self.a = a
                            self.bs = bs
                        }
                        
                        enum CodingKeys: CodingKey { case a, bs }
                        init(from decoder: Decoder) throws {
                            let container = try decoder.container(keyedBy: CodingKeys.self)
                            a = try container.decode(A.self, forKey: .a)
                            if try container.decodeNil(forKey: .bs) {
                                fatalError("Test failed")
                            } else {
                                bs = try container.decode([B].self, forKey: .bs)
                            }
                        }
                    }
                    
                    // Record.fetchAll
                    do {
                        let records = try Record.fetchAll(db, request)
                        try XCTAssertEqual(records, [
                            Record(
                                a: A(row: ["cola1": 1, "cola2": "a1"]),
                                bs: [
                                    B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                                    B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                                ]),
                            Record(
                                a: A(row: ["cola1": 2, "cola2": "a2"]),
                                bs: [
                                    B(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                                ]),
                            Record(
                                a: A(row: ["cola1": 3, "cola2": "a3"]),
                                bs: []),
                            ])
                    }
                    
                    // Record.fetchOne
                    do {
                        let record = try Record.fetchOne(db, request)!
                        try XCTAssertEqual(record, Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            bs: [
                                B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                                B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                            ]))
                    }
                }
            }
            
            // Request with filters
            do {
                let request = A
                    .filter(Column("cola1") != 3)
                    .including(all: A
                        .hasMany(B.self)
                        .filter(Column("colb1") == 4)
                        .orderByPrimaryKey()
                        .forKey("bs1"))
                    .including(all: A
                        .hasMany(B.self)
                        .filter(Column("colb1") != 4)
                        .orderByPrimaryKey()
                        .forKey("bs2"))
                    .orderByPrimaryKey()
                
                struct Record: FetchableRecord, Decodable, Equatable {
                    var a: A
                    var bs1: [B]
                    var bs2: [B]
                }
                
                // Record.fetchAll
                do {
                    let records = try Record.fetchAll(db, request)
                    try XCTAssertEqual(records, [
                        Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            bs1: [
                                B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                            ],
                            bs2: [
                                B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                            ]),
                        Record(
                            a: A(row: ["cola1": 2, "cola2": "a2"]),
                            bs1: [],
                            bs2: [
                                B(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                            ]),
                        ])
                }
                
                // Record.fetchOne
                do {
                    let record = try Record.fetchOne(db, request)!
                    try XCTAssertEqual(record, Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        bs1: [
                            B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                        ],
                        bs2: [
                            B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                        ]))
                }
            }
        }
    }
    
    func testIncludingAllHasManyScalar() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.read { db in
            // Plain request
            do {
                let request = A
                    .including(all: A
                        .hasMany(B.self)
                        .select(Column("colb2"))
                        .distinct()
                        .order(Column("colb2")))
                    .orderByPrimaryKey()
                
                // Array
                do {
                    struct Record: FetchableRecord, Decodable, Equatable {
                        var a: A
                        var bs: [Int64]
                    }
                    
                    // Record.fetchAll
                    do {
                        let records = try Record.fetchAll(db, request)
                        try XCTAssertEqual(records, [
                            Record(
                                a: A(row: ["cola1": 1, "cola2": "a1"]),
                                bs: [1]),
                            Record(
                                a: A(row: ["cola1": 2, "cola2": "a2"]),
                                bs: [2]),
                            Record(
                                a: A(row: ["cola1": 3, "cola2": "a3"]),
                                bs: []),
                            ])
                    }
                    
                    // Record.fetchOne
                    do {
                        let record = try Record.fetchOne(db, request)!
                        try XCTAssertEqual(record, Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            bs: [1]))
                    }
                }
                
                // Set
                do {
                    struct Record: FetchableRecord, Decodable, Equatable {
                        var a: A
                        var bs: Set<Int64>
                    }
                    
                    // Record.fetchAll
                    do {
                        let records = try Record.fetchAll(db, request)
                        try XCTAssertEqual(records, [
                            Record(
                                a: A(row: ["cola1": 1, "cola2": "a1"]),
                                bs: [1]),
                            Record(
                                a: A(row: ["cola1": 2, "cola2": "a2"]),
                                bs: [2]),
                            Record(
                                a: A(row: ["cola1": 3, "cola2": "a3"]),
                                bs: []),
                            ])
                    }
                    
                    // Record.fetchOne
                    do {
                        let record = try Record.fetchOne(db, request)!
                        try XCTAssertEqual(record, Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            bs: [1]))
                    }
                }
            }
        }
    }

    func testIncludingAllHasManyIncludingAllHasMany() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.read { db in
            // Plain request
            do {
                let request = A
                    .including(all: A
                        .hasMany(C.self)
                        .including(all: C
                            .hasMany(D.self)
                            .orderByPrimaryKey())
                        .orderByPrimaryKey())
                    .orderByPrimaryKey()
                
                struct Record: FetchableRecord, Decodable, Equatable {
                    struct CInfo: Decodable, Equatable {
                        var c: C
                        var ds: [D]
                    }
                    var a: A
                    var cs: [CInfo]
                }
                
                // Record.fetchAll
                do {
                    let records = try Record.fetchAll(db, request)
                    try XCTAssertEqual(records, [
                        Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            cs: [
                                Record.CInfo(
                                    c: C(row: ["colc1": 7, "colc2": 1]),
                                    ds: [
                                        D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"]),
                                    ]),
                            ]),
                        Record(
                            a: A(row: ["cola1": 2, "cola2": "a2"]),
                            cs: [
                                Record.CInfo(
                                    c: C(row: ["colc1": 8, "colc2": 2]),
                                    ds: [
                                        D(row: ["cold1": 11, "cold2": 8, "cold3": "d2"]),
                                        D(row: ["cold1": 12, "cold2": 8, "cold3": "d3"]),
                                    ]),
                                Record.CInfo(
                                    c: C(row: ["colc1": 9, "colc2": 2]),
                                    ds: [
                                        D(row: ["cold1": 13, "cold2": 9, "cold3": "d4"]),
                                    ]),
                            ]),
                        Record(
                            a: A(row: ["cola1": 3, "cola2": "a3"]),
                            cs: []),
                        ])
                }
                
                // Record.fetchOne
                do {
                    let record = try Record.fetchOne(db, request)!
                    try XCTAssertEqual(record, Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        cs: [
                            Record.CInfo(
                                c: C(row: ["colc1": 7, "colc2": 1]),
                                ds: [
                                    D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"]),
                                ]),
                        ]))
                }
            }
            
            // Request with avoided prefetch
            do {
                let request = A
                    .including(all: A
                        .hasMany(C.self)
                        .none()
                        .including(all: C
                            .hasMany(D.self)
                            .orderByPrimaryKey())
                        .orderByPrimaryKey())
                    .orderByPrimaryKey()
                
                struct Record: FetchableRecord, Decodable, Equatable {
                    struct CInfo: Decodable, Equatable {
                        var c: C
                        var ds: [D]
                    }
                    var a: A
                    var cs: [CInfo]
                }
                
                // Record.fetchAll
                do {
                    let records = try Record.fetchAll(db, request)
                    try XCTAssertEqual(records, [
                        Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            cs: []),
                        Record(
                            a: A(row: ["cola1": 2, "cola2": "a2"]),
                            cs: []),
                        Record(
                            a: A(row: ["cola1": 3, "cola2": "a3"]),
                            cs: []),
                        ])
                }
                
                // Record.fetchOne
                do {
                    let record = try Record.fetchOne(db, request)!
                    try XCTAssertEqual(record, Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        cs: []))
                }
            }
            
            // Request with filters
            do {
                let request = A
                    .filter(Column("cola1") != 3)
                    .including(all: A
                        .hasMany(C.self)
                        .filter(Column("colc1") > 7)
                        .including(all: C
                            .hasMany(D.self)
                            .filter(Column("cold1") == 11)
                            .orderByPrimaryKey()
                            .forKey("ds1"))
                        .including(all: C
                            .hasMany(D.self)
                            .filter(Column("cold1") != 11)
                            .orderByPrimaryKey()
                            .forKey("ds2"))
                        .orderByPrimaryKey()
                        .forKey("cs1"))
                    .including(all: A
                        .hasMany(C.self)
                        .filter(Column("colc1") < 9)
                        .including(all: C
                            .hasMany(D.self)
                            .filter(Column("cold1") == 11)
                            .orderByPrimaryKey()
                            .forKey("ds1"))
                        .including(all: C
                            .hasMany(D.self)
                            .filter(Column("cold1") != 11)
                            .orderByPrimaryKey()
                            .forKey("ds2"))
                        .orderByPrimaryKey()
                        .forKey("cs2"))
                    .orderByPrimaryKey()
                
                struct Record: FetchableRecord, Decodable, Equatable {
                    struct CInfo: Decodable, Equatable {
                        var c: C
                        var ds1: [D]
                        var ds2: [D]
                    }
                    var a: A
                    var cs1: [CInfo]
                    var cs2: [CInfo]
                }
                
                // Record.fetchAll
                do {
                    let records = try Record.fetchAll(db, request)
                    try XCTAssertEqual(records, [
                        Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            cs1: [],
                            cs2: [
                                Record.CInfo(
                                    c: C(row: ["colc1": 7, "colc2": 1]),
                                    ds1: [],
                                    ds2: [
                                        D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"]),
                                    ]),
                            ]),
                        Record(
                            a: A(row: ["cola1": 2, "cola2": "a2"]),
                            cs1: [
                                Record.CInfo(
                                    c: C(row: ["colc1": 8, "colc2": 2]),
                                    ds1: [
                                        D(row: ["cold1": 11, "cold2": 8, "cold3": "d2"]),
                                    ],
                                    ds2: [
                                        D(row: ["cold1": 12, "cold2": 8, "cold3": "d3"]),
                                    ]),
                                Record.CInfo(
                                    c: C(row: ["colc1": 9, "colc2": 2]),
                                    ds1: [],
                                    ds2: [
                                        D(row: ["cold1": 13, "cold2": 9, "cold3": "d4"]),
                                    ]),
                            ],
                            cs2: [
                                Record.CInfo(
                                    c: C(row: ["colc1": 8, "colc2": 2]),
                                    ds1: [
                                        D(row: ["cold1": 11, "cold2": 8, "cold3": "d2"]),
                                    ],
                                    ds2: [
                                        D(row: ["cold1": 12, "cold2": 8, "cold3": "d3"]),
                                    ]),
                            ]),
                        ])
                }
                
                // Record.fetchOne
                do {
                    let record = try Record.fetchOne(db, request)!
                    try XCTAssertEqual(record, Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        cs1: [],
                        cs2: [
                            Record.CInfo(
                                c: C(row: ["colc1": 7, "colc2": 1]),
                                ds1: [],
                                ds2: [
                                    D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"]),
                                ]),
                        ]))
                }
            }
        }
    }
    
    func testIncludingAllHasManyIncludingRequiredOrOptionalHasMany() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.read { db in
            // Plain request
            do {
                let request = A
                    .including(all: A
                        .hasMany(C.self)
                        .including(required: C
                            .hasMany(D.self)
                            .orderByPrimaryKey())
                        .orderByPrimaryKey())
                    .orderByPrimaryKey()
                
                struct Record: FetchableRecord, Decodable, Equatable {
                    struct CInfo: Decodable, Equatable {
                        var c: C
                        var d: D
                    }
                    var a: A
                    var cs: [CInfo]
                }
                
                // Record.fetchAll
                do {
                    let records = try Record.fetchAll(db, request)
                    try XCTAssertEqual(records, [
                        Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            cs: [
                                Record.CInfo(
                                    c: C(row: ["colc1": 7, "colc2": 1]),
                                    d: D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"])),
                            ]),
                        Record(
                            a: A(row: ["cola1": 2, "cola2": "a2"]),
                            cs: [
                                Record.CInfo(
                                    c: C(row: ["colc1": 8, "colc2": 2]),
                                    d: D(row: ["cold1": 11, "cold2": 8, "cold3": "d2"])),
                                Record.CInfo(
                                    c: C(row: ["colc1": 8, "colc2": 2]),
                                    d: D(row: ["cold1": 12, "cold2": 8, "cold3": "d3"])),
                                Record.CInfo(
                                    c: C(row: ["colc1": 9, "colc2": 2]),
                                    d: D(row: ["cold1": 13, "cold2": 9, "cold3": "d4"])),
                            ]),
                        Record(
                            a: A(row: ["cola1": 3, "cola2": "a3"]),
                            cs: []),
                        ])
                }
                
                // Record.fetchOne
                do {
                    let record = try Record.fetchOne(db, request)!
                    try XCTAssertEqual(record, Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        cs: [
                            Record.CInfo(
                                c: C(row: ["colc1": 7, "colc2": 1]),
                                d: D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"])),
                        ]))
                }
            }
            
            // Request with avoided prefetch
            do {
                let request = A
                    .including(all: A
                        .hasMany(C.self)
                        .none()
                        .including(required: C
                            .hasMany(D.self)
                            .orderByPrimaryKey())
                        .orderByPrimaryKey())
                    .orderByPrimaryKey()
                
                struct Record: FetchableRecord, Decodable, Equatable {
                    struct CInfo: Decodable, Equatable {
                        var c: C
                        var d: D
                    }
                    var a: A
                    var cs: [CInfo]
                }
                
                // Record.fetchAll
                do {
                    let records = try Record.fetchAll(db, request)
                    try XCTAssertEqual(records, [
                        Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            cs: []),
                        Record(
                            a: A(row: ["cola1": 2, "cola2": "a2"]),
                            cs: []),
                        Record(
                            a: A(row: ["cola1": 3, "cola2": "a3"]),
                            cs: []),
                        ])
                }
                
                // Record.fetchOne
                do {
                    let record = try Record.fetchOne(db, request)!
                    try XCTAssertEqual(record, Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        cs: []))
                }
            }
            
            // Request with filters
            do {
                let request = A
                    .filter(Column("cola1") != 3)
                    .including(all: A
                        .hasMany(C.self)
                        .filter(Column("colc1") > 7)
                        .including(optional: C
                            .hasMany(D.self)
                            .filter(Column("cold1") == 11)
                            .orderByPrimaryKey()
                            .forKey("ds1"))
                        .including(required: C
                            .hasMany(D.self)
                            .filter(Column("cold1") != 11)
                            .orderByPrimaryKey()
                            .forKey("ds2"))
                        .orderByPrimaryKey()
                        .forKey("cs1"))
                    .including(all: A
                        .hasMany(C.self)
                        .filter(Column("colc1") < 9)
                        .including(optional: C
                            .hasMany(D.self)
                            .filter(Column("cold1") == 11)
                            .orderByPrimaryKey()
                            .forKey("ds1"))
                        .including(required: C
                            .hasMany(D.self)
                            .filter(Column("cold1") != 11)
                            .orderByPrimaryKey()
                            .forKey("ds2"))
                        .orderByPrimaryKey()
                        .forKey("cs2"))
                    .orderByPrimaryKey()
                
                struct Record: FetchableRecord, Decodable, Equatable {
                    struct CInfo: Decodable, Equatable {
                        var c: C
                        var d1: D?
                        var d2: D
                    }
                    var a: A
                    var cs1: [CInfo]
                    var cs2: [CInfo]
                }
                
                // Record.fetchAll
                do {
                    let records = try Record.fetchAll(db, request)
                    try XCTAssertEqual(records, [
                        Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            cs1: [],
                            cs2: [
                                Record.CInfo(
                                    c: C(row: ["colc1": 7, "colc2": 1]),
                                    d1: nil,
                                    d2: D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"])),
                            ]),
                        Record(
                            a: A(row: ["cola1": 2, "cola2": "a2"]),
                            cs1: [
                                Record.CInfo(
                                    c: C(row: ["colc1": 8, "colc2": 2]),
                                    d1: D(row: ["cold1": 11, "cold2": 8, "cold3": "d2"]),
                                    d2: D(row: ["cold1": 12, "cold2": 8, "cold3": "d3"])),
                                Record.CInfo(
                                    c: C(row: ["colc1": 9, "colc2": 2]),
                                    d1: nil,
                                    d2: D(row: ["cold1": 13, "cold2": 9, "cold3": "d4"])),
                            ],
                            cs2: [
                                Record.CInfo(
                                    c: C(row: ["colc1": 8, "colc2": 2]),
                                    d1: D(row: ["cold1": 11, "cold2": 8, "cold3": "d2"]),
                                    d2: D(row: ["cold1": 12, "cold2": 8, "cold3": "d3"])),
                            ]),
                        ])
                }
                
                // Record.fetchOne
                do {
                    let record = try Record.fetchOne(db, request)!
                    try XCTAssertEqual(record, Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        cs1: [],
                        cs2: [
                            Record.CInfo(
                                c: C(row: ["colc1": 7, "colc2": 1]),
                                d1: nil,
                                d2: D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"])),
                        ]))
                }
            }
        }
    }
    
    func testIncludingAllHasManyThroughHasManyUsingHasMany() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.read { db in
            // Plain request
            do {
                let request = A
                    .including(all: A
                        .hasMany(D.self, through: A.hasMany(C.self), using: C.hasMany(D.self))
                        .orderByPrimaryKey())
                    .orderByPrimaryKey()
                
                struct Record: FetchableRecord, Decodable, Equatable {
                    var a: A
                    var ds: [D]
                }
                
                // Record.fetchAll
                do {
                    let records = try Record.fetchAll(db, request)
                    try XCTAssertEqual(records, [
                        Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            ds: [
                                D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"]),
                            ]),
                        Record(
                            a: A(row: ["cola1": 2, "cola2": "a2"]),
                            ds: [
                                D(row: ["cold1": 11, "cold2": 8, "cold3": "d2"]),
                                D(row: ["cold1": 12, "cold2": 8, "cold3": "d3"]),
                                D(row: ["cold1": 13, "cold2": 9, "cold3": "d4"]),
                            ]),
                        Record(
                            a: A(row: ["cola1": 3, "cola2": "a3"]),
                            ds: []),
                        ])
                }
                
                // Record.fetchOne
                do {
                    let record = try Record.fetchOne(db, request)!
                    try XCTAssertEqual(record, Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        ds: [
                            D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"]),
                        ]))
                }
            }
            
            // Request with filters
            do {
                let request = A
                    .filter(Column("cola1") != 3)
                    .including(all: A
                        .hasMany(D.self, through: A.hasMany(C.self).filter(Column("colc1") == 8).forKey("cs1"), using: C.hasMany(D.self))
                        .orderByPrimaryKey()
                        .forKey("ds1"))
                    .including(all: A
                        .hasMany(D.self, through: A.hasMany(C.self).forKey("cs2"), using: C.hasMany(D.self))
                        .filter(Column("cold1") != 11)
                        .orderByPrimaryKey()
                        .forKey("ds2"))
                    .including(all: A
                        .hasMany(D.self, through: A.hasMany(C.self).forKey("cs2"), using: C.hasMany(D.self))
                        .filter(Column("cold1") == 11)
                        .orderByPrimaryKey()
                        .forKey("ds3"))
                    .orderByPrimaryKey()
                
                struct Record: FetchableRecord, Decodable, Equatable {
                    var a: A
                    var ds1: [D]
                    var ds2: [D]
                    var ds3: [D]
                }
                
                // Record.fetchAll
                do {
                    let records = try Record.fetchAll(db, request)
                    try XCTAssertEqual(records, [
                        Record(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            ds1: [],
                            ds2: [
                                D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"]),
                            ],
                            ds3: []),
                        Record(
                            a: A(row: ["cola1": 2, "cola2": "a2"]),
                            ds1: [
                                D(row: ["cold1": 11, "cold2": 8, "cold3": "d2"]),
                                D(row: ["cold1": 12, "cold2": 8, "cold3": "d3"]),
                            ],
                            ds2: [
                                D(row: ["cold1": 12, "cold2": 8, "cold3": "d3"]),
                                D(row: ["cold1": 13, "cold2": 9, "cold3": "d4"]),
                            ],
                            ds3: [
                                D(row: ["cold1": 11, "cold2": 8, "cold3": "d2"]),
                            ]),
                        ])
                }
                
                // Record.fetchOne
                do {
                    let record = try Record.fetchOne(db, request)!
                    try XCTAssertEqual(record, Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        ds1: [],
                        ds2: [
                            D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"]),
                        ],
                        ds3: []))
                }
            }
        }
    }
    
    func testIncludingOptionalBelongsToIncludingAllHasMany() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            // Plain request
            do {
                let request = B
                    .including(optional: B
                        .belongsTo(A.self)
                        .including(all: A
                            .hasMany(C.self)
                            .orderByPrimaryKey())
                    )
                    .orderByPrimaryKey()
                
                // Record (nested)
                do {
                    struct Record: FetchableRecord, Decodable, Equatable {
                        struct AInfo: Decodable, Equatable {
                            var a: A
                            var cs: [C]
                        }
                        var b: B
                        var a: AInfo?
                    }
                    
                    // Record.fetchAll
                    do {
                        let records = try Record.fetchAll(db, request)
                        try XCTAssertEqual(records, [
                            Record(
                                b: B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                                a: Record.AInfo(
                                    a: A(row: ["cola1": 1, "cola2": "a1"]),
                                    cs: [
                                        C(row: ["colc1": 7, "colc2": 1]),
                                    ])),
                            Record(
                                b: B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                                a: Record.AInfo(
                                    a: A(row: ["cola1": 1, "cola2": "a1"]),
                                    cs: [
                                        C(row: ["colc1": 7, "colc2": 1]),
                                    ])),
                            Record(
                                b: B(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                                a: Record.AInfo(
                                    a: A(row: ["cola1": 2, "cola2": "a2"]),
                                    cs: [
                                        C(row: ["colc1": 8, "colc2": 2]),
                                        C(row: ["colc1": 9, "colc2": 2]),
                                    ])),
                            Record(
                                b: B(row: ["colb1": 14, "colb2": nil, "colb3": "b4"]),
                                a: nil),
                            ])
                    }
                    
                    // Record.fetchOne
                    do {
                        let record = try Record.fetchOne(db, request)!
                        try XCTAssertEqual(record, Record(
                            b: B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                            a: Record.AInfo(
                                a: A(row: ["cola1": 1, "cola2": "a1"]),
                                cs: [
                                    C(row: ["colc1": 7, "colc2": 1]),
                                ])))
                    }
                }
                
                // Record (flat)
                do {
                    struct Record: FetchableRecord, Decodable, Equatable {
                        var b: B
                        var a: A?
                        var cs: [C] // not optional
                    }
                    
                    // Record.fetchAll
                    do {
                        let records = try Record.fetchAll(db, request)
                        try XCTAssertEqual(records, [
                            Record(
                                b: B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                                a: A(row: ["cola1": 1, "cola2": "a1"]),
                                cs: [
                                    C(row: ["colc1": 7, "colc2": 1]),
                                ]),
                            Record(
                                b: B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                                a: A(row: ["cola1": 1, "cola2": "a1"]),
                                cs: [
                                    C(row: ["colc1": 7, "colc2": 1]),
                                ]),
                            Record(
                                b: B(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                                a: A(row: ["cola1": 2, "cola2": "a2"]),
                                cs: [
                                    C(row: ["colc1": 8, "colc2": 2]),
                                    C(row: ["colc1": 9, "colc2": 2]),
                                ]),
                            Record(
                                b: B(row: ["colb1": 14, "colb2": nil, "colb3": "b4"]),
                                a: nil,
                                cs: []),
                            ])
                    }
                    
                    // Record.fetchOne
                    do {
                        let record = try Record.fetchOne(db, request)!
                        try XCTAssertEqual(record, Record(
                            b: B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            cs: [
                                C(row: ["colc1": 7, "colc2": 1]),
                            ]))
                    }
                }
            }
            
            // Request with filters
            do {
                let request = B
                    .including(optional: B
                        .belongsTo(A.self)
                        .filter(Column("cola2") == "a1")
                        .including(all: A
                            .hasMany(C.self)
                            .filter(Column("colc1") == 9)
                            .orderByPrimaryKey()
                            .forKey("cs1"))
                        .including(all: A
                            .hasMany(C.self)
                            .filter(Column("colc1") != 9)
                            .orderByPrimaryKey()
                            .forKey("cs2"))
                        .forKey("a1"))
                    .including(optional: B
                        .belongsTo(A.self)
                        .filter(Column("cola2") == "a2")
                        .including(all: A
                            .hasMany(C.self)
                            .filter(Column("colc1") == 9)
                            .orderByPrimaryKey()
                            .forKey("cs1"))
                        .including(all: A
                            .hasMany(C.self)
                            .filter(Column("colc1") != 9)
                            .orderByPrimaryKey()
                            .forKey("cs2"))
                        .forKey("a2"))
                    .orderByPrimaryKey()
                
                struct Record: FetchableRecord, Decodable, Equatable {
                    struct AInfo: Decodable, Equatable {
                        var a: A
                        var cs1: [C]
                        var cs2: [C]
                    }
                    var b: B
                    var a1: AInfo?
                    var a2: AInfo?
                }
                
                // Record.fetchAll
                do {
                    let records = try Record.fetchAll(db, request)
                    try XCTAssertEqual(records, [
                        Record(
                            b: B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                            a1: Record.AInfo(
                                a: A(row: ["cola1": 1, "cola2": "a1"]),
                                cs1: [],
                                cs2: [
                                    C(row: ["colc1": 7, "colc2": 1]),
                                ]),
                            a2: nil),
                        Record(
                            b: B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                            a1: Record.AInfo(
                                a: A(row: ["cola1": 1, "cola2": "a1"]),
                                cs1: [],
                                cs2: [
                                    C(row: ["colc1": 7, "colc2": 1]),
                                ]),
                            a2: nil),
                        Record(
                            b: B(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                            a1: nil,
                            a2: Record.AInfo(
                                a: A(row: ["cola1": 2, "cola2": "a2"]),
                                cs1: [
                                    C(row: ["colc1": 9, "colc2": 2]),
                                ],
                                cs2: [
                                    C(row: ["colc1": 8, "colc2": 2]),
                                ])),
                        Record(
                            b: B(row: ["colb1": 14, "colb2": nil, "colb3": "b4"]),
                            a1: nil,
                            a2: nil),
                        ])
                }
                
                // Record.fetchOne
                do {
                    let record = try Record.fetchOne(db, request)!
                    try XCTAssertEqual(record, Record(
                        b: B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                        a1: Record.AInfo(
                            a: A(row: ["cola1": 1, "cola2": "a1"]),
                            cs1: [],
                            cs2: [
                                C(row: ["colc1": 7, "colc2": 1]),
                            ]),
                        a2: nil))
                }
            }
        }
    }
    
    func testJoiningOptionalHasOneThroughIncludingAllHasMany() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            // Plain request
            do {
                let request = D
                    .joining(optional: D
                        .hasOne(A.self, through: D.belongsTo(C.self), using: C.belongsTo(A.self))
                        .including(all: A
                            .hasMany(B.self)
                            .orderByPrimaryKey()))
                    .orderByPrimaryKey()
                
                // Record (flat)
                do {
                    struct Record: FetchableRecord, Decodable, Equatable {
                        var d: D
                        var bs: [B] // not optional
                    }
                    
                    // Record.fetchAll
                    do {
                        let records = try Record.fetchAll(db, request)
                        try XCTAssertEqual(records, [
                            Record(
                                d: D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"]),
                                bs: [
                                    B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                                    B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                                ]),
                            Record(
                                d: D(row: ["cold1": 11, "cold2": 8, "cold3": "d2"]),
                                bs: [
                                    B(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                                ]),
                            Record(
                                d: D(row: ["cold1": 12, "cold2": 8, "cold3": "d3"]),
                                bs: [
                                    B(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                                ]),
                            Record(
                                d: D(row: ["cold1": 13, "cold2": 9, "cold3": "d4"]),
                                bs: [
                                    B(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                                ]),
                            Record(
                                d: D(row: ["cold1": 14, "cold2": nil, "cold3": "d5"]),
                                bs: []),
                            ])
                    }
                    
                    // Record.fetchOne
                    do {
                        let record = try Record.fetchOne(db, request)!
                        try XCTAssertEqual(record, Record(
                            d: D(row: ["cold1": 10, "cold2": 7, "cold3": "d1"]),
                            bs: [
                                B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                                B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                            ]))
                    }
                }
            }
        }
    }
    
    func testSelfJoin() throws {
        struct Employee: TableRecord, FetchableRecord, Decodable, Hashable {
            static let subordinates = hasMany(Employee.self, key: "subordinates")
            static let manager = belongsTo(Employee.self, key: "manager")
            var id: Int64
            var managerId: Int64?
            var name: String
        }

        let dbQueue = try makeDatabaseQueue()
        try dbQueue.write { db in
            try db.create(table: "employee") { t in
                t.autoIncrementedPrimaryKey("id")
                t.belongsTo("manager", inTable: "employee", onDelete: .restrict)
                t.column("name", .text)
            }
            try db.execute(sql: """
                INSERT INTO employee (id, managerId, name) VALUES (1, NULL, 'Arthur');
                INSERT INTO employee (id, managerId, name) VALUES (2, 1, 'Barbara');
                INSERT INTO employee (id, managerId, name) VALUES (3, 1, 'Craig');
                INSERT INTO employee (id, managerId, name) VALUES (4, 2, 'David');
                INSERT INTO employee (id, managerId, name) VALUES (5, NULL, 'Eve');
                """)
            
            struct EmployeeInfo: FetchableRecord, Decodable, Equatable {
                var employee: Employee
                var manager: Employee?
                var subordinates: Set<Employee>
            }
            
            let request = Employee
                .including(optional: Employee.manager)
                .including(all: Employee.subordinates)
                .orderByPrimaryKey()
            
            let employeeInfos: [EmployeeInfo] = try EmployeeInfo.fetchAll(db, request)
            XCTAssertEqual(employeeInfos, [
                EmployeeInfo(
                    employee: Employee(id: 1, managerId: nil, name: "Arthur"),
                    manager: nil,
                    subordinates: [
                        Employee(id: 2, managerId: 1, name: "Barbara"),
                        Employee(id: 3, managerId: 1, name: "Craig"),
                    ]),
                EmployeeInfo(
                    employee: Employee(id: 2, managerId: 1, name: "Barbara"),
                    manager: Employee(id: 1, managerId: nil, name: "Arthur"),
                    subordinates: [
                        Employee(id: 4, managerId: 2, name: "David"),
                    ]),
                EmployeeInfo(
                    employee: Employee(id: 3, managerId: 1, name: "Craig"),
                    manager: Employee(id: 1, managerId: nil, name: "Arthur"),
                    subordinates: []),
                EmployeeInfo(
                    employee: Employee(id: 4, managerId: 2, name: "David"),
                    manager: Employee(id: 2, managerId: 1, name: "Barbara"),
                    subordinates: []),
                EmployeeInfo(
                    employee: Employee(id: 5, managerId: nil, name: "Eve"),
                    manager: nil,
                    subordinates: []),
            ])
        }
    }
    
    func testIncludingAllHasMany_ColumnDecodingStrategy() throws {
        struct AnyKey: CodingKey {
            var stringValue: String
            var intValue: Int? { nil }
            init(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }
        
        struct XA: TableRecord, FetchableRecord, Decodable, Equatable {
            static let databaseTableName = "a"
            static let databaseColumnDecodingStrategy = DatabaseColumnDecodingStrategy.custom { column in
                AnyKey(stringValue: "x\(column)")
            }
            var xcola1: Int64
            var xcola2: String
        }
        
        struct XB: TableRecord, FetchableRecord, Decodable, Equatable, Hashable {
            static let databaseTableName = "b"
            static let databaseColumnDecodingStrategy = DatabaseColumnDecodingStrategy.custom { column in
                AnyKey(stringValue: "x\(column)")
            }
            var xcolb1: Int64
            var xcolb2: Int64?
            var xcolb3: String
        }
        
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.read { db in
            do {
                struct XRecord: FetchableRecord, Decodable, Equatable {
                    var xa: XA
                    var xbs: [XB]
                }
                
                let request = XA
                    .including(all: XA
                                .hasMany(XB.self, key: "xbs")
                                .orderByPrimaryKey())
                    .orderByPrimaryKey()
                
                let records = try XRecord.fetchAll(db, request)
                try XCTAssertEqual(records, [
                    XRecord(
                        xa: XA(row: ["cola1": 1, "cola2": "a1"]),
                        xbs: [
                            XB(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                            XB(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                        ]),
                    XRecord(
                        xa: XA(row: ["cola1": 2, "cola2": "a2"]),
                        xbs: [
                            XB(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                        ]),
                    XRecord(
                        xa: XA(row: ["cola1": 3, "cola2": "a3"]),
                        xbs: []),
                ])
            }
            
            do {
                struct XRecord: FetchableRecord, Decodable, Equatable {
                    var xa: XA
                    var bs: [B]
                }
                
                let request = XA
                    .including(all: XA
                                .hasMany(B.self)
                                .orderByPrimaryKey())
                    .orderByPrimaryKey()
                
                let records = try XRecord.fetchAll(db, request)
                try XCTAssertEqual(records, [
                    XRecord(
                        xa: XA(row: ["cola1": 1, "cola2": "a1"]),
                        bs: [
                            B(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                            B(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                        ]),
                    XRecord(
                        xa: XA(row: ["cola1": 2, "cola2": "a2"]),
                        bs: [
                            B(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                        ]),
                    XRecord(
                        xa: XA(row: ["cola1": 3, "cola2": "a3"]),
                        bs: []),
                ])
            }
            
            do {
                struct XRecord: FetchableRecord, Decodable, Equatable {
                    var a: A
                    var xbs: [XB]
                }
                
                let request = A
                    .including(all: A
                                .hasMany(XB.self, key: "xbs")
                                .orderByPrimaryKey())
                    .orderByPrimaryKey()
                
                let records = try XRecord.fetchAll(db, request)
                try XCTAssertEqual(records, [
                    XRecord(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        xbs: [
                            XB(row: ["colb1": 4, "colb2": 1, "colb3": "b1"]),
                            XB(row: ["colb1": 5, "colb2": 1, "colb3": "b2"]),
                        ]),
                    XRecord(
                        a: A(row: ["cola1": 2, "cola2": "a2"]),
                        xbs: [
                            XB(row: ["colb1": 6, "colb2": 2, "colb3": "b3"]),
                        ]),
                    XRecord(
                        a: A(row: ["cola1": 3, "cola2": "a3"]),
                        xbs: []),
                ])
            }
        }
    }
    
    // Regression test for <https://github.com/groue/GRDB.swift/issues/1804>
    func testIncludingAllHasMany_FetchableRecordIsPreferredOverDecodable() throws {
        struct CustomizedB: TableRecord, FetchableRecord, Decodable, Equatable {
            static let databaseTableName = "b"
            var colb1: Int64
            var colb2: Int64?
            var colb3: String
            
            init(colb1: Int64, colb2: Int64?, colb3: String) {
                self.colb1 = colb1
                self.colb2 = colb2
                self.colb3 = colb3
            }
            
            init(row: Row) throws {
                colb1 = row["colb1"]
                colb2 = row["colb2"]
                colb3 = (row["colb3"] as String) + " (FetchableRecord)"
            }
        }
        
        struct Record: FetchableRecord, Decodable, Equatable {
            var a: A
            var bs: [CustomizedB]
        }
        
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.read { db in
            let request = A
                .including(all: A
                    .hasMany(CustomizedB.self)
                    .orderByPrimaryKey())
                .orderByPrimaryKey()
                
            let records = try Record.fetchAll(db, request)
            try XCTAssertEqual(records, [
                Record(
                    a: A(row: ["cola1": 1, "cola2": "a1"]),
                    bs: [
                        CustomizedB(colb1: 4, colb2: 1, colb3: "b1 (FetchableRecord)"),
                        CustomizedB(colb1: 5, colb2: 1, colb3: "b2 (FetchableRecord)"),
                    ]),
                Record(
                    a: A(row: ["cola1": 2, "cola2": "a2"]),
                    bs: [
                        CustomizedB(colb1: 6, colb2: 2, colb3: "b3 (FetchableRecord)"),
                    ]),
                Record(
                    a: A(row: ["cola1": 3, "cola2": "a3"]),
                    bs: []),
            ])
        }
    }
    
    // Regression test for <https://github.com/groue/GRDB.swift/issues/1804>
    func testIncludingAllHasManyScalar_DatabaseValueConvertibleIsPreferredOverDecodable() throws {
        struct Value: Decodable, DatabaseValueConvertible, Hashable {
            var string: String
            
            init(string: String) {
                self.string = string
            }
            
            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                string = try container.decode(String.self) + " (Decodable)"
            }
            
            var databaseValue: DatabaseValue {
                fatalError("irrelevant")
            }
            
            static func fromDatabaseValue(_ dbValue: DatabaseValue) -> Value? {
                String.fromDatabaseValue(dbValue).map { Value(string: $0 + " (DatabaseValueConvertible)") }
            }
        }
        
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.read { db in
            let request = A
                .including(all: A
                    .hasMany(B.self)
                    .select(Column("colb3"))
                    .order(Column("colb3")))
                .orderByPrimaryKey()
                
            // Array
            do {
                struct Record: FetchableRecord, Decodable, Equatable {
                    var a: A
                    var bs: [Value]
                }
                
                let records = try Record.fetchAll(db, request)
                try XCTAssertEqual(records, [
                    Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        bs: [
                            Value(string: "b1 (DatabaseValueConvertible)"),
                            Value(string: "b2 (DatabaseValueConvertible)"),
                        ]),
                    Record(
                        a: A(row: ["cola1": 2, "cola2": "a2"]),
                        bs: [
                            Value(string: "b3 (DatabaseValueConvertible)"),
                        ]),
                    Record(
                        a: A(row: ["cola1": 3, "cola2": "a3"]),
                        bs: []),
                ])
            }
            
            // Set
            do {
                struct Record: FetchableRecord, Decodable, Equatable {
                    var a: A
                    var bs: Set<Value>
                }
                
                let records = try Record.fetchAll(db, request)
                try XCTAssertEqual(records, [
                    Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        bs: [
                            Value(string: "b1 (DatabaseValueConvertible)"),
                            Value(string: "b2 (DatabaseValueConvertible)"),
                        ]),
                    Record(
                        a: A(row: ["cola1": 2, "cola2": "a2"]),
                        bs: [
                            Value(string: "b3 (DatabaseValueConvertible)"),
                        ]),
                    Record(
                        a: A(row: ["cola1": 3, "cola2": "a3"]),
                        bs: []),
                ])
            }
            
            // Single-value wrapper
            do {
                struct Wrapper: Decodable, Equatable {
                    var value: Value
                    
                    init(value: Value) {
                        self.value = value
                    }
                    
                    init(from decoder: Decoder) throws {
                        let container = try decoder.singleValueContainer()
                        value = try container.decode(Value.self)
                    }
                }
                
                struct Record: FetchableRecord, Decodable, Equatable {
                    var a: A
                    var bs: [Wrapper]
                }
                
                let records = try Record.fetchAll(db, request)
                try XCTAssertEqual(records, [
                    Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        bs: [
                            Wrapper(value: Value(string: "b1 (DatabaseValueConvertible)")),
                            Wrapper(value: Value(string: "b2 (DatabaseValueConvertible)")),
                        ]),
                    Record(
                        a: A(row: ["cola1": 2, "cola2": "a2"]),
                        bs: [
                            Wrapper(value: Value(string: "b3 (DatabaseValueConvertible)")),
                        ]),
                    Record(
                        a: A(row: ["cola1": 3, "cola2": "a3"]),
                        bs: []),
                ])
            }
        }
    }
    
    func testIncludingAllHasManyScalar_DateDecodingStrategy() throws {
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.read { db in
            // Array
            do {
                // The date decoding strategy of the record that prefetches
                // dates must be used.
                struct Record: FetchableRecord, Decodable, Equatable {
                    // Decodes "b1" as 1970-01-01 00:00:01 +0000, etc.
                    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy {
                        guard column == "colb3" else { return .deferredToDate }
                        return .custom { dbValue in
                            String.fromDatabaseValue(dbValue).map { string in
                                Date(timeIntervalSince1970: Double(string.dropFirst())!)
                            }
                        }
                    }
                    
                    var a: A
                    var bs: [Date]
                }
                
                let request = A
                    .including(all: A
                        .hasMany(B.self)
                        .select(Column("colb3"))
                        .order(Column("colb3")))
                    .orderByPrimaryKey()
                    
                let records = try Record.fetchAll(db, request)
                try XCTAssertEqual(records, [
                    Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        bs: [
                            Date(timeIntervalSince1970: 1),
                            Date(timeIntervalSince1970: 2),
                        ]),
                    Record(
                        a: A(row: ["cola1": 2, "cola2": "a2"]),
                        bs: [
                            Date(timeIntervalSince1970: 3),
                        ]),
                    Record(
                        a: A(row: ["cola1": 3, "cola2": "a3"]),
                        bs: []),
                ])
            }
            
            // Array of optionals
            do {
                // The date decoding strategy of the record that prefetches
                // dates must be used.
                struct Record: FetchableRecord, Decodable, Equatable {
                    // Decodes "b1" as 1970-01-01 00:00:01 +0000, etc.
                    static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy {
                        guard column == "colb3" else { return .deferredToDate }
                        return .custom { dbValue in
                            String.fromDatabaseValue(dbValue).map { string in
                                Date(timeIntervalSince1970: Double(string.dropFirst())!)
                            }
                        }
                    }
                    
                    var a: A
                    var bs: [Date?]
                }
                
                let request = A
                    .including(all: A
                        .hasMany(B.self)
                        .select(sql: "NULLIF(colb3, 'b2') AS colb3")
                        .order(Column("colb1")))
                    .orderByPrimaryKey()
                    
                let records = try Record.fetchAll(db, request)
                try XCTAssertEqual(records, [
                    Record(
                        a: A(row: ["cola1": 1, "cola2": "a1"]),
                        bs: [
                            Date(timeIntervalSince1970: 1),
                            nil,
                        ]),
                    Record(
                        a: A(row: ["cola1": 2, "cola2": "a2"]),
                        bs: [
                            Date(timeIntervalSince1970: 3),
                        ]),
                    Record(
                        a: A(row: ["cola1": 3, "cola2": "a3"]),
                        bs: []),
                ])
            }
        }
    }
    
    func testIncludingAllHasMany_PrefetchedRecordDateDecodingStrategy() throws {
        // A prefetched record must be decoded with its own date
        // decoding strategy.
        struct DatedB: TableRecord, FetchableRecord, Decodable, Equatable {
            static let databaseTableName = "b"
            
            // Decodes "b1" as 1970-01-01 00:00:01 +0000, etc.
            static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy {
                .custom { dbValue in
                    String.fromDatabaseValue(dbValue).map { string in
                        Date(timeIntervalSince1970: Double(string.dropFirst())!)
                    }
                }
            }
            
            var colb1: Int64
            var colb3: Date
        }
        
        struct Record: FetchableRecord, Decodable, Equatable {
            static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy {
                .custom { _ in .distantPast }
            }
            
            var a: A
            var bs: [DatedB]
        }
        
        let dbQueue = try makeDatabaseQueue()
        try dbQueue.read { db in
            let request = A
                .including(all: A
                    .hasMany(DatedB.self, key: "bs")
                    .orderByPrimaryKey())
                .orderByPrimaryKey()
                
            let records = try Record.fetchAll(db, request)
            try XCTAssertEqual(records, [
                Record(
                    a: A(row: ["cola1": 1, "cola2": "a1"]),
                    bs: [
                        DatedB(colb1: 4, colb3: Date(timeIntervalSince1970: 1)),
                        DatedB(colb1: 5, colb3: Date(timeIntervalSince1970: 2)),
                    ]),
                Record(
                    a: A(row: ["cola1": 2, "cola2": "a2"]),
                    bs: [
                        DatedB(colb1: 6, colb3: Date(timeIntervalSince1970: 3)),
                    ]),
                Record(
                    a: A(row: ["cola1": 3, "cola2": "a3"]),
                    bs: []),
            ])
        }
    }
}
