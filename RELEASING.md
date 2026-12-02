# Releasing a New Version

- Tests
    - `make distclean test`
    - Build and run GRDBDemo
    - Check for performance regression with GRDBOSXPerformanceTests
- On https://github.com/swiftlyfalling/SQLiteLib upgrade, update SQLite version in Documentation/CustomSQLiteBuilds.md
- Update GRDB version number and release date in:
    - CHANGELOG.md
    - README.md
    - Support/Info.plist
- Commit and tag
- Look for undesired tags: `git for-each-ref --format '%(refname) %(authorname)' refs/tags | sort -V`
- Push to the `master` branch
- Push to the `development` branch
- Push to the `GRDB8` branch
- Update [performance comparison](https://github.com/groue/GRDB.swift/wiki/Performance):

    `make test_performance | Tests/parsePerformanceTests.rb | Tests/generatePerformanceReport.rb`
