# mesh

Use this package when you need a surface as data: a list of vertices and a list of faces that name them by index, over a vertex type you choose.

Class: atom.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Install

- `.package(url: "https://github.com/rule-codes/mesh", branch: "main")`
- `.product(name: "Mesh", package: "mesh")`

## Products

- `Mesh` (library)

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27

## Interface

### Mesh

- `Mesh` (struct)
- `Mesh.Element` (enum)
- `Mesh.Error` (enum)
- `Mesh.Join` (enum)
- `Mesh.Sampler` (struct)
- `Mesh.Sampler.Location` (struct)
- `Mesh.Seam` (enum)
- `Mesh.Span` (enum)
- `Mesh.Volume` (struct)
- `Mesh.Volume.Cell` (struct)
