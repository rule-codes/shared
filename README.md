# shared

One value that many holders read and change.

Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

## Limits

- The function `follow` of a `Shared.Source` calls `changed` once when it starts to listen, and then after each change of what the source holds. A source that skips the first call can miss a change made between the first load and that moment.
- A change made here that is not saved yet stays when the source changes: the save then replaces what the source holds.
- A `Shared` may not be read or changed inside its own `mutate`: the program hangs. The same holds for setting its `Memory` there.
- Swift's Observation is told before a change, so `onChange` reads the old value. With the trait `Observer`, `onChange` runs after the change. A change of an absent part tells nobody.
- A source made with `read` answers at once: `open(default:)` gives what it holds, and a change is there when `changed` returns, unless a change made here is not saved yet. A source made with `load` gives the default until the load has ended.
- A change made before the first load has ended is a change of the default. Wait for `load()` where the change must build on what the source holds.

## Install

- `.package(url: "https://github.com/rule-codes/shared", branch: "main")`
- `.product(name: "Shared", package: "shared")`
- `.product(name: "Shared Source", package: "shared")`

## Products

- `Shared` (library)
- `Shared Source` (library)

## Traits

- `Observer`
- `Source`

## Platforms

- macOS 27
- iOS 27
- tvOS 27
- watchOS 27
- visionOS 27
