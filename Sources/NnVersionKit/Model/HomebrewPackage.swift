/// A package in a Homebrew tap, identified by its kind and name.
public enum HomebrewPackage: Equatable, Sendable {
    /// A cask, read from `Casks/<name>.rb` in the tap.
    case cask(String)

    /// A formula, read from `Formula/<name>.rb` in the tap.
    case formula(String)
}
