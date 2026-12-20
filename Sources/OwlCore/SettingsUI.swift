// SPDX-License-Identifier: GPL-3.0-or-later
// Settings building blocks shared by every pane: a scrolling page of cards, each card a stack of rows
// with a tinted icon, a title, an optional caption and a trailing control.
import SwiftUI

/// A scrolling settings page: cards stacked with even spacing, full width.
public struct SettingsPage<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .toggleStyle(.switch)
    }
}

/// A rounded card. `title` sits inside the card's top; `footer` explains the card under its rows.
public struct SettingsCard<Content: View>: View {
    private let title: String?
    private let footer: String?
    private let content: Content

    public init(_ title: String? = nil, footer: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            content
            if let footer {
                Text(footer)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.045)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
    }
}

/// A thin rule between groups of rows inside one card.
public struct SettingsDivider: View {
    public init() {}
    public var body: some View { Divider().opacity(0.6) }
}

/// The tinted square icon at the start of a row.
public struct SettingsIcon: View {
    private let symbol: String

    public init(_ symbol: String) {
        self.symbol = symbol
    }

    public var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(Color.accentColor)
            .frame(width: 26, height: 26)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.accentColor.opacity(0.14)))
            .accessibilityHidden(true)
    }
}

/// One row: icon, title, caption, then the control. `indented` lines a row up under the title of the row above.
public struct SettingsRow<Trailing: View>: View {
    private let symbol: String?
    private let title: String
    private let subtitle: String?
    private let indented: Bool
    private let trailing: Trailing

    public init(_ title: String, symbol: String? = nil, subtitle: String? = nil, indented: Bool = false,
                @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.symbol = symbol
        self.subtitle = subtitle
        self.indented = indented
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 10) {
            if let symbol {
                SettingsIcon(symbol)
            } else if indented {
                Color.clear.frame(width: 26, height: 1)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)  // title + caption read as one; the control stays its own
            Spacer(minLength: 12)
            trailing
        }
    }
}

extension SettingsRow where Trailing == EmptyView {
    public init(_ title: String, symbol: String? = nil, subtitle: String? = nil, indented: Bool = false) {
        self.init(title, symbol: symbol, subtitle: subtitle, indented: indented) { EmptyView() }
    }
}

/// A row whose control is a switch.
public struct SettingsToggle: View {
    private let title: String
    private let symbol: String?
    private let subtitle: String?
    private let indented: Bool
    @Binding private var isOn: Bool

    public init(_ title: String, symbol: String? = nil, subtitle: String? = nil, indented: Bool = false,
                isOn: Binding<Bool>) {
        self.title = title
        self.symbol = symbol
        self.subtitle = subtitle
        self.indented = indented
        _isOn = isOn
    }

    public var body: some View {
        SettingsRow(title, symbol: symbol, subtitle: subtitle, indented: indented) {
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch)
        }
    }
}

/// A row whose control is a pop-up menu.
public struct SettingsMenu<Value: Hashable, Options: View>: View {
    private let title: String
    private let symbol: String?
    private let subtitle: String?
    private let indented: Bool
    @Binding private var selection: Value
    private let options: Options

    public init(_ title: String, symbol: String? = nil, subtitle: String? = nil, indented: Bool = false,
                selection: Binding<Value>, @ViewBuilder options: () -> Options) {
        self.title = title
        self.symbol = symbol
        self.subtitle = subtitle
        self.indented = indented
        _selection = selection
        self.options = options()
    }

    public var body: some View {
        SettingsRow(title, symbol: symbol, subtitle: subtitle, indented: indented) {
            Picker(title, selection: $selection) { options }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
        }
    }
}
