import CoreGraphics

enum LaterDoLayout {
    static let panelSize = CGSize(width: 390, height: 500)
    static let horizontalInset: CGFloat = 15
    static let contentWidth = panelSize.width - horizontalInset * 2
    static let taskCardSize = CGSize(width: 280, height: 40)
    static let cardCornerRadius: CGFloat = 20
    static let collapsedTopInset: CGFloat = 14
    static let iconCenterInWorkspace = CGPoint(x: 38, y: 180)
    static let iconCenterFromPanelTop = CGPoint(
        x: horizontalInset + iconCenterInWorkspace.x,
        y: collapsedTopInset + iconCenterInWorkspace.y
    )
    static let inputPillHeight = taskCardSize.height
    static let expandedInputTopInset = iconCenterFromPanelTop.y - inputPillHeight / 2
}
