// Copyright (C) 2026 LayerTwo Labs and contributors
// Licensed under the GNU General Public License v2.0 or later
// SPDX-License-Identifier: GPL-2.0-or-later

// SwiftUI only — `import Foundation` would make CGFloat ambiguous in the Fuse-Android pass.
import SwiftUI
import WalletService

/// The create-wallet entropy step: swipe to add your own randomness to the device's.
///
/// Reached straight from New wallet — there are no options any more (always mixed, always swipe). The
/// input box opens prefilled with the device's random hex, and swipes are appended to it. "Use this
/// entropy" unlocks after a few seconds of swiping (`minimumBits`) — well short of a full bar, since
/// the device's randomness alone is a full-strength seed; the bar shows how much the user added.
///
/// The grid must NOT sit in a scrolling container: SkipUI threads `_scrollAxes` into the Compose drag
/// detector, so a scrolling ancestor steals vertical swipes (§10).
struct EntropyInputScreen: View {
    @Environment(AppState.self) var app
    @Environment(\.dismiss) var dismiss

    /// Create the wallet: the field, its word count, and the name the user settled on.
    let onComplete: (_ field: String, _ wordCount: Int, _ label: String) -> Void
    /// What the name step offers before the user edits it ("Wallet 3").
    let defaultName: String
    /// The create view model's error, if the last submit failed. Shown on both this screen and the
    /// name step: creation is triggered from the name step, but a failure there pops nothing, and
    /// a user who backs out to swipe again should still see why.
    let errorMessage: String?

    @State var vm: EntropyViewModel
    @State var layout: [Character] = EntropyAlphabet.shuffled()
    @State var isEditing = false
    @State var editText = ""
    @State var copied = false   // not `private` — Fuse bridges @State to Compose (skip-fuse rule)
    @State var showEditedGate = false   // the "anyone with this string has this wallet" gate (#20)
    @State var goToPreview = false

    /// `model` comes from the session New wallet's Continue created, which already drew this session's
    /// device randomness and timestamp.
    init(model: EntropyViewModel, defaultName: String, errorMessage: String? = nil,
         onComplete: @escaping (_ field: String, _ wordCount: Int, _ label: String) -> Void) {
        self.onComplete = onComplete
        self.defaultName = defaultName
        self.errorMessage = errorMessage
        _vm = State(initialValue: model)
    }

    var body: some View {
        ZStack {
            Theme.Colors.bg0.ignoresSafeArea()
            swipeLayout
        }
        .navigationTitle(Text("Enter entropy", bundle: .module, comment: "entropy input screen title"))
        // Freeze the CSPRNG prefix + timestamp when the screen is actually shown — SwiftUI can build a
        // NavigationLink destination eagerly and fire onDisappear on it, which wiped them before the
        // user ever arrived.
        .onAppear { vm.beginSessionIfNeeded() }
        .sheet(isPresented: $isEditing) { editSheet }
        // Goes to the name step rather than creating. The words were already shown here, live, so
        // the step after the grid is for the one thing left to decide — what to call the wallet.
        .navigationDestination(isPresented: $goToPreview) {
            NameWalletScreen(field: vm.field, wordCount: vm.effectiveWordCount,
                             defaultName: defaultName, errorMessage: errorMessage,
                             onConfirm: onComplete)
        }
        // An edited field only goes on once the user claims it. Whoever wrote the string has the
        // wallet, so a pasted one from anyone else is theirs, not the user's (#20).
        .alert(Text("Make a wallet from pasted text?", bundle: .module,
                    comment: "edited entropy: ownership gate title"),
               isPresented: $showEditedGate) {
            Button(role: .cancel) { } label: {
                Text("Cancel", bundle: .module, comment: "edited entropy: cancel the ownership gate")
            }
            Button(role: .destructive) {
                goToPreview = true
            } label: {
                Text("I wrote it myself", bundle: .module, comment: "edited entropy: confirm ownership")
            }
        } message: {
            Text("Anyone who has this exact string has this wallet. Continue only if you wrote it yourself and nobody else has seen it.",
                 bundle: .module, comment: "edited entropy: ownership gate body")
        }
        // NO `.onDisappear { vm.wipe() }`. It fires when the name step is pushed on TOP of this
        // screen, not only when the flow is left — so going forward to look at your words wiped them,
        // and coming back handed you a fresh session. A minute of swiping lost for having checked.
        //
        // Dropping it costs little: the view model is `@State`, so it is released when this screen is
        // popped, and an explicit wipe was never secure erasure anyway (Swift `String` gives no way to
        // zero its storage). The wipe on completion still runs — `CreateViewModel` clears the field as
        // soon as the wallet exists.
    }

    // MARK: - Layouts

    /// Fixed column: nothing here scrolls, so the grid keeps every drag it receives.
    private var swipeLayout: some View {
        VStack(alignment: .leading, spacing: Theme.Space.x3) {
            if let errorMessage {
                Text(verbatim: errorMessage)
                    .textStyle(.sm)
                    .foregroundStyle(Theme.Colors.negative)
            }
            producedString
            meter
            livePhrase
            EntropyGridView(characters: layout,
                            columns: EntropyAlphabet.columns,
                            rows: EntropyAlphabet.rows) { character, startsGesture in
                vm.recordSwipe(character, startsGesture: startsGesture)
            }
            // The grid takes whatever is left and may be squeezed — cells can be small here without
            // cost, because there is no wrong cell to mis-hit and denser cells actually yield more
            // transitions per unit of finger travel. The minimum just stops it collapsing at 24 words.
            .frame(minHeight: 200, maxHeight: .infinity)
            HStack {
                Button { layout = EntropyAlphabet.shuffled() } label: {
                    Text("Shuffle", bundle: .module, comment: "shuffle the entropy keyboard layout")
                }
                Spacer()
                Button { vm.clear() } label: {
                    Text("Start over", bundle: .module, comment: "clear entropy input")
                }
            }
            .textStyle(.sm)
            .tint(Theme.Colors.accent)
            continueButton
        }
        .padding(Theme.Space.gutter)
    }

    // MARK: - Pieces

    /// The whole hashed field: prefilled with version, word count, device randomness and timestamp,
    /// followed by what the grid has produced so far.
    ///
    /// **Bottom-anchored by rotating the scroll view, not by asking it to scroll.** SkipUI supports
    /// neither of the direct routes: `ScrollViewReader`/`scrollTo` compiles and is a silent no-op, and
    /// `.defaultScrollAnchor` / `.scrollIndicators` do not exist at all ("no member
    /// defaultScrollAnchor"). What it does support is `ScrollView` and `rotationEffect`.
    ///
    /// So the scroll view is turned 180° and its content turned back. The two rotations cancel
    /// visually — the text reads normally — but the scroll *axis* stays reversed, which makes the
    /// view's natural resting position (its "top") the bottom of the content. New characters therefore
    /// stay in view with no behaviour to depend on, on either platform, and the view is still a real
    /// scroll view you can drag back through.
    private var producedString: some View {
        VStack(alignment: .leading, spacing: Theme.Space.x1) {
            ScrollView {
                Text(verbatim: vm.displayedInput)
                    .font(.jbMono(11, .regular))
                    .foregroundStyle(Theme.Colors.text0)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .rotationEffect(.degrees(180))
            }
            .rotationEffect(.degrees(180))
            // It sits right under the navigation bar, so iOS 26 blurred it as a scroll edge.
            .noScrollEdgeEffect()
            .frame(height: 84)
            Text(verbatim: vm.userInput.isEmpty
                    ? "Swipe below to add your own randomness"
                    : "\(vm.userInput.count) swiped characters added")
                .textStyle(.xs)
                .foregroundStyle(Theme.Colors.text2)
        }
    }

    /// How far along you are, and the way out to an audit.
    private var meter: some View {
        VStack(alignment: .leading, spacing: Theme.Space.x2) {
            ProgressView(value: vm.progress)
                .tint(meterColor)
            HStack {
                // Text only when there is something to act on. In the ordinary case the bar IS the
                // status — a number in bits invited comparison with a random number generator's, and
                // there is nothing useful to say beyond "keep going", which the bar already says.
                if let status = statusText {
                    Text(verbatim: status)
                        .textStyle(.xs)
                        .foregroundStyle(meterColor)
                }
                Spacer()
                Button {
                    editText = vm.field
                    isEditing = true
                } label: {
                    Text("Edit", bundle: .module, comment: "edit the entropy string by hand")
                        .textStyle(.xs)
                }
                .tint(Theme.Colors.accent)
                // The field IS the seed, so it goes out sensitive: local-only, cleared after a minute.
                Button {
                    Clipboard.copySensitive(vm.field)
                    copied = true
                    Task {
                        try? await Task.sleep(nanoseconds: 3_000_000_000)
                        copied = false
                    }
                } label: {
                    if copied {
                        Text("Copied — clears in a minute", bundle: .module,
                             comment: "sensitive copy confirmation: clipboard is cleared after a minute")
                            .textStyle(.xs)
                    } else {
                        Text("Copy", bundle: .module, comment: "copy the entropy field for auditing")
                            .textStyle(.xs)
                    }
                }
                .tint(Theme.Colors.accent)
                .padding(.leading, Theme.Space.x3)
            }
            // This count is an ESTIMATE from a model of how unpredictable swiping is — it is not the
            // same thing as bits from a random number generator, and showing a bare number in the same
            // units invites exactly that reading.
            // Tell them what to DO. The earlier version explained why the number can't be trusted,
            // which is true but is not what someone staring at a half-full bar needs from it.
            Text(verbatim: instructionText)
                .textStyle(.xs)
                .foregroundStyle(Theme.Colors.text2)
        }
    }

    /// The words the current entropy would produce, updating live as the user swipes.
    ///
    /// Watching them churn is the point: it makes visible that every character is changing the wallet,
    /// which is otherwise an article of faith. Dimmed until the bar fills — they will keep changing
    /// while the user is still swiping, so they aren't the words to write down yet.
    ///
    /// This is the only place the words appear before the wallet exists (the step after the grid names
    /// the wallet; it does not repeat them — Jake, 2026-11-10), so they are set at a size that can be
    /// read rather than glanced at: 14pt medium, secondary rather than faint while they churn. The
    /// grid below gives up a little height for it, which it can afford (see its frame).
    private var livePhrase: some View {
        VStack(alignment: .leading, spacing: Theme.Space.x2) {
            Text(vm.isFull
                    ? "Your recovery phrase"
                    : "Recovery phrase so far — keeps changing as you go",
                 bundle: .module, comment: "live seed phrase label")
                .textStyle(.overline)
                .foregroundStyle(Theme.Colors.text2)
            Text(verbatim: phrase.isEmpty ? "…" : phrase)
                .font(.jbMono(14, .medium))
                .lineSpacing(3)
                .foregroundStyle(vm.isFull ? Theme.Colors.text0 : Theme.Colors.text1)
                // Height reserved for the FULL phrase from the start. Otherwise the block grows from
                // one line to four as the words appear, and the grid visibly shrinks under it.
                .frame(maxWidth: .infinity, minHeight: reservedPhraseHeight,
                       alignment: .topLeading)
        }
        .padding(Theme.Space.x3)
        .background(Theme.Colors.bg1)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.sm))
    }

    /// Space set aside for the phrase, sized to the longest it can get at this word count — 12 words
    /// wrap to two or three lines at 14pt mono on a phone, 24 to four or five.
    private var reservedPhraseHeight: CGFloat {
        vm.effectiveWordCount == 24 ? 104 : 62
    }

    /// Derived through the same path that will create the wallet, so what is shown is what gets made.
    private var phrase: String {
        app.previewEntropyMnemonic(field: vm.field, wordCount: vm.effectiveWordCount) ?? ""
    }

    private var continueButton: some View {
        Button {
            if vm.needsOwnershipAcknowledgement { showEditedGate = true } else { goToPreview = true }
        } label: {
            Text("Use this entropy", bundle: .module, comment: "continue to the name step")
                .textStyle(.button)
                .foregroundStyle(Theme.Colors.accentText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Theme.Space.x4)
                .background(
                    RoundedRectangle(cornerRadius: Theme.Radius.md)
                        .fill(Theme.Colors.accent)
                )
        }
        .buttonStyle(.plain)
        .disabled(!vm.canContinue)
        .opacity(vm.canContinue ? 1 : 0.6)
    }

    // MARK: - Edit

    /// The whole string in a text editor — paste a saved one to reproduce (prove) its wallet, or change
    /// it to test. Saved as written (`EntropyViewModel.applyEdit`); the swipe minimum doesn't apply,
    /// but it must carry device randomness, is never shown green, and is gated on ownership (#20).
    private var editSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Theme.Space.x3) {
                Text("This is exactly what gets hashed. Paste a string you saved to get the same wallet again — and only one you wrote yourself: anyone who has it has the wallet.",
                     bundle: .module, comment: "entropy edit sheet explanation")
                    .textStyle(.xs)
                    .foregroundStyle(Theme.Colors.text1)
                TextEditor(text: $editText)
                    .textFieldStyle(.plain)
                    .font(.jbMono(13, .regular))
                    .foregroundStyle(Theme.Colors.text0)
                    .autocorrectionDisabled()
                    .noAutocapitalization()
                    .plainEditorBackground()
                    .fieldBoxInset()
                    .frame(maxHeight: .infinity)
                    .background(Theme.Colors.bg2)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.sm))
            }
            .padding(Theme.Space.gutter)
            .background(Theme.Colors.bg0)
            .navigationTitle(Text("Edit entropy", bundle: .module, comment: "entropy edit sheet title"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CloseToolbarButton { isEditing = false } }
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmToolbarButton {
                        vm.applyEdit(editText)
                        isEditing = false
                    }
                }
            }
        }
    }

    // MARK: - Copy

    /// What to do, and the reassurance that the device is contributing too.
    private var instructionText: String {
        if vm.isEdited {
            return "This wallet will be exactly as secret as the pasted string. Anyone who has it has the wallet — only use a string you wrote yourself."
        }
        return "Swipe over the box randomly for a few seconds to continue, or until the bar fills. The more the better — it's mixed with the device's randomness."
    }

    /// Red until the minimum swiping (the button is still off), amber once it can continue, green
    /// when the bar is full.
    private var meterColor: Color {
        // Never green for an edited field: the meter can't vouch for text the user brought (#20).
        if vm.isEdited { return vm.canContinue ? Theme.Colors.warning : Theme.Colors.negative }
        if !vm.hasMinimumInput { return Theme.Colors.negative }
        if !vm.isFull { return Theme.Colors.warning }
        return Theme.Colors.positive
    }

    /// Says what is missing rather than just a stuck bar — told only "keep going", a user assumes the
    /// feature is broken.
    ///
    /// **No bit counts.** Quoting "153/128 bits" put our figure in the same units as a random number
    /// generator's, which is exactly the false equivalence to avoid: a CSPRNG's 128 bits is a guarantee
    /// about a process, ours is a model of human behaviour.
    private var statusText: String? {
        if vm.isEdited {
            switch vm.editedFieldProblem {
            case .none:
                return "Pasted string · \(vm.effectiveWordCount) words · only as secret as the text itself"
            case .some(.notAField):
                return "Must start with v1&12& or v1&24&"
            case .some(.noDeviceRandomness):
                return "No device randomness — the third part must be 64 hex characters"
            }
        }
        switch vm.rejection {
        case .none:
            return "Plenty — nice work"
        case .some(.notEnoughBits):
            // Below the minimum, say why the button is still off; past it, nudge toward a full bar.
            return vm.hasMinimumInput ? "That'll do… but why stop?"
                                      : "Keep swiping to continue"
        case .some(.tooFewDistinctCharacters(let got, let want)):
            return "Use more variety — \(got)/\(want) different characters"
        case .some(.repetitivePattern):
            return "Too repetitive — vary it"
        }
    }
}
