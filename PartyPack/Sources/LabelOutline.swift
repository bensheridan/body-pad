import SpriteKit

extension SKLabelNode {
    /// Shows `text` with a dark outline, so it stays readable on top of the players. Uses the label's font and colour.
    func setOutlined(_ text: String) {
        attributedText = NSAttributedString(string: text, attributes: [
            .font: UIFont(name: fontName ?? "", size: fontSize) ?? UIFont.boldSystemFont(ofSize: fontSize),
            .foregroundColor: fontColor ?? .white,
            .strokeColor: UIColor(white: 0.05, alpha: 1),
            .strokeWidth: -6,    // negative: outline and fill
        ])
    }
}
