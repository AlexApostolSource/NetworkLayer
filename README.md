# NetworkLayer

**NetworkLayer** is a Swift package designed to provide a modular and reusable networking layer. It supports **iOS** and is built with **Swift Package Manager (SPM)**. The package also includes core utilities in a separate module, **NLCore**.
## [Documentation](https://deepwiki.com/AlexApostolSource/NetworkLayer)
## Features

- Networking layer abstraction for REST API calls.
- Supports iOS (min iOS 16).
- Simple and flexible architecture.
- Easily extensible for different network-related functionalities.

## Requirements

- iOS 16.0+
- Xcode 16.0+

## Installation

### Swift Package Manager

You can add **NetworkLayer** to your project using **Swift Package Manager**.

1. In Xcode, select **File > Swift Packages > Add Package Dependency**.
2. Enter the repository URL:

```
https://github.com/AlexApostolSource/NetworkLayer.git
```

3. Choose the appropriate version or branch.
4. Add the `NetworkLayer` package to your target.

### Package.swift

Alternatively, if you're using a `Package.swift` file, you can add **NetworkLayer** as a dependency like so:

```swift
// swift-tools-version: 5.10.0
import PackageDescription

let package = Package(
    name: "YourProject",
    dependencies: [
        .package(url: "https://github.com/AlexApostolSource/NetworkLayer.git", from: "2.3.1"),
    ],
    targets: [
        .target(name: "YourProject", dependencies: ["NetworkLayer"]),
    ]
)
```

## Contributing

Contributions are welcome! Feel free to open issues, submit pull requests, or suggest improvements. Please adhere to the following guidelines:

1. Fork the repository.
2. Create a new branch for your feature or bugfix.
3. Make your changes, ensuring that your code follows the style of the project.
4. Write tests to cover new functionality or bug fixes.
5. Submit a pull request.

## License

This project is licensed under the **MIT License**. See the [LICENSE](LICENSE) file for details.
