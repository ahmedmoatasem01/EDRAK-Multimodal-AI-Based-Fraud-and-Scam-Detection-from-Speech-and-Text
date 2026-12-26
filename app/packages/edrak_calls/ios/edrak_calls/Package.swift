// swift-tools-version: 5.9

import PackageDescription

let package = Package(
  name: "edrak_calls",
  platforms: [
    .iOS("15.0")
  ],
  products: [
    .library(name: "edrak-calls", targets: ["edrak_calls"])
  ],
  dependencies: [
    .package(name: "FlutterFramework", path: "../FlutterFramework")
  ],
  targets: [
    .target(
      name: "edrak_calls",
      dependencies: [
        .product(name: "FlutterFramework", package: "FlutterFramework")
      ]
    )
  ]
)
