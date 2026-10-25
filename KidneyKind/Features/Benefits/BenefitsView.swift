import SwiftUI

// MARK: - Answers

/// Everything the benefits check needs. Persisted per account on this device; nil = not done yet.
struct BenefitsAnswers: Codable, Equatable {
    enum Age: String, Codable, CaseIterable { case under65, over65 }
    enum Stage: String, Codable, CaseIterable { case early, late, dialysis, transplant }
    enum Work: String, Codable, CaseIterable { case working, unableToWork, retired, notWorking }
    enum Income: String, Codable, CaseIterable { case low, lowerMiddle, middle, high }
    enum Insurance: String, Codable, CaseIterable { case employer, marketplace, medicare, medicaid, none }

    var age: Age?
    var stage: Stage?
    var work: Work?
    var income: Income?
    var insurance: Set<Insurance> = []
    var workCredits: Bool?
    var veteran: Bool?
    var note = ""

    var isComplete: Bool {
        age != nil && stage != nil && work != nil && income != nil
            && !insurance.isEmpty && workCredits != nil && veteran != nil
    }

    var onDialysisOrTransplant: Bool { stage == .dialysis || stage == .transplant }
    var lowIncome: Bool { income == .low || income == .lowerMiddle }
    var hasMedicare: Bool { insurance.contains(.medicare) }
}

// MARK: - Rules

struct Benefit: Identifiable {
    var id: String { title }
    var title: String
    var summary: String
    var howToApply: String
    var symbol: String
    /// Specifics shown when the card is tapped.
    var details: [String]
    var matches: (BenefitsAnswers) -> Bool
}

/// ponytail: plain US federal rules; verify with a social worker. State programs vary too much to encode here.
enum BenefitsRules {
    static let all: [Benefit] = [
        Benefit(
            title: "Medicare through ESRD",
            summary: "People on dialysis or with a kidney transplant can get Medicare at any age, if you, a spouse or a parent paid enough Social Security taxes.",
            howToApply: "Ask your dialysis or transplant social worker, or call Social Security at 1-800-772-1213.",
            symbol: "cross.case.fill",
            details: [
                "Dialysis: coverage usually starts the 4th month of in-center dialysis, or the 1st month if you train for home dialysis in the first 3 months.",
                "Transplant: coverage can start the month you're admitted, or up to 2 months earlier if the hospital stay is delayed.",
                "Part A pays for hospital stays and the transplant surgery. It also pays your living donor's medical costs.",
                "Part B pays 80% of outpatient dialysis, home dialysis supplies, doctor visits and lab work after the yearly deductible.",
                "Original Medicare only pays for ambulance rides when medically needed. Many Medicare Advantage plans add rides to dialysis, plus dental, vision and hearing.",
                "Since 2021, people with ESRD can join a Medicare Advantage plan.",
                "Coverage ends 12 months after you stop dialysis, or 36 months after a successful transplant.",
            ],
            matches: { $0.onDialysisOrTransplant && $0.workCredits == true && !$0.hasMedicare }
        ),
        Benefit(
            title: "Medicare (age 65+)",
            summary: "You are eligible for Medicare Parts A and B based on age.",
            howToApply: "Enroll at ssa.gov/medicare or call 1-800-772-1213.",
            symbol: "cross.case.fill",
            details: [
                "Part A covers hospital stays; most people pay no premium for it.",
                "Part B covers dialysis, doctor visits, labs and up to 6 kidney disease education sessions if you have stage 4 CKD.",
                "Part B also covers medical nutrition therapy with a registered dietitian for kidney disease, if you're not on dialysis.",
                "Part D covers prescription drugs, with a yearly cap on out-of-pocket drug costs.",
                "Original Medicare only pays for ambulance rides when medically needed. Many Medicare Advantage plans add rides to appointments, dental, vision, hearing and gym memberships.",
                "Sign up during the 7 months around your 65th birthday to avoid lifelong late penalties.",
            ],
            matches: { $0.age == .over65 && !$0.hasMedicare }
        ),
        Benefit(
            title: "Social Security Disability Insurance (SSDI)",
            summary: "Dialysis and transplant recipients usually meet Social Security's kidney disease listing. Stage 4–5 CKD can also qualify based on lab results.",
            howToApply: "Apply at ssa.gov/disability or call 1-800-772-1213. Your nephrologist's records are the core of the claim.",
            symbol: "figure.walk",
            details: [
                "A monthly payment based on your past earnings.",
                "On dialysis: you usually qualify under listing 6.03. After a transplant: you're treated as disabled for at least 1 year (listing 6.04).",
                "Not on dialysis: stage 4–5 CKD can qualify with low eGFR plus complications (listing 6.05).",
                "Payments start after a 5-month waiting period. You can get up to 12 months of back pay.",
                "You get Medicare after 24 months of SSDI, or sooner through ESRD rules.",
                "Ticket to Work lets you try working again without losing benefits right away.",
            ],
            matches: { $0.work == .unableToWork && $0.workCredits == true && $0.stage != .early }
        ),
        Benefit(
            title: "Supplemental Security Income (SSI)",
            summary: "Monthly cash for people with a disability and limited income and assets. Most SSI recipients also get Medicaid.",
            howToApply: "Apply at ssa.gov/ssi or call 1-800-772-1213.",
            symbol: "dollarsign.circle.fill",
            details: [
                "A monthly federal payment of just under $1,000 for one person in 2026. Some states add more.",
                "Assets must be under $2,000 for one person or $3,000 for a couple. Your home and one car don't count.",
                "In most states SSI automatically gives you Medicaid.",
                "You can apply for SSI and SSDI at the same time.",
            ],
            matches: { $0.work == .unableToWork && $0.lowIncome && $0.stage != .early }
        ),
        Benefit(
            title: "Medicaid",
            summary: "Free or low-cost health coverage based on income. Covers dialysis, medications and often rides to appointments.",
            howToApply: "Apply through your state Medicaid office or at healthcare.gov.",
            symbol: "heart.text.square.fill",
            details: [
                "Covers dialysis, doctor visits, hospital stays, lab work and medications, usually with little or no copay.",
                "Free rides to dialysis and appointments (non-emergency medical transportation), or mileage paid back if a friend drives you.",
                "If you also have Medicare, Medicaid can pay your Medicare premiums and copays.",
                "Many states add dental, vision and in-home help. Coverage varies by state.",
                "Coverage can often start up to 3 months before the month you applied, paying bills you already have.",
            ],
            matches: { $0.lowIncome && !$0.insurance.contains(.medicaid) }
        ),
        Benefit(
            title: "Medicare Savings Programs & Extra Help",
            summary: "Your state can pay your Medicare premiums and copays, and Extra Help lowers Part D drug costs.",
            howToApply: "Call your State Health Insurance Assistance Program (SHIP) at 1-877-839-2675, or apply for Extra Help at ssa.gov/extrahelp.",
            symbol: "pills.fill",
            details: [
                "QMB pays your Part A and B premiums, deductibles and copays, including your 20% share of dialysis.",
                "SLMB and QI pay your Part B premium, which goes back into your Social Security check.",
                "Extra Help lowers Part D premiums and deductibles and keeps drug copays to a few dollars.",
                "With Extra Help you can change drug plans once a month.",
            ],
            matches: { $0.hasMedicare && $0.lowIncome }
        ),
        Benefit(
            title: "AKF Health Insurance Premium Program",
            summary: "The American Kidney Fund helps dialysis patients pay insurance premiums, plus emergency grants for transport, medication and utilities.",
            howToApply: "Ask your dialysis social worker to apply, or call AKF at 1-800-795-3226.",
            symbol: "hand.raised.fill",
            details: [
                "Pays premiums for Medicare Part B, Medigap, employer plans, COBRA and Marketplace plans.",
                "Safety Net grants help with rides to dialysis, medication, utilities and other urgent costs.",
                "Grants for transplant costs are also available.",
                "Your dialysis social worker applies for you.",
            ],
            matches: { $0.stage == .dialysis && $0.income != .high }
        ),
        Benefit(
            title: "Medicare immunosuppressive drug coverage",
            summary: "Part B-ID keeps covering anti-rejection drugs after regular Medicare ends 36 months post-transplant, if you have no other coverage.",
            howToApply: "Call Social Security at 1-800-772-1213 and ask about Part B-ID.",
            symbol: "pills.fill",
            details: [
                "Covers only anti-rejection drugs, not doctor visits or other care.",
                "You must have had Medicare when you got your transplant.",
                "It has a monthly premium; Medicare Savings Programs can help pay it.",
                "You can't have other coverage for these drugs, like an employer plan or Medicaid.",
            ],
            matches: { $0.stage == .transplant }
        ),
        Benefit(
            title: "Marketplace health insurance with subsidies",
            summary: "With no coverage, you can buy a plan at healthcare.gov. Kidney disease can't raise your price, and most people qualify for premium tax credits.",
            howToApply: "Apply at healthcare.gov. Losing coverage or a diagnosis change may open a special enrollment period.",
            symbol: "shield.fill",
            details: [
                "Plans can't turn you down or charge more because of kidney disease.",
                "Premium tax credits lower your monthly cost based on income.",
                "Silver plans have lower deductibles and copays if your income is lower.",
                "All plans cover dialysis, prescriptions and hospital care, with a yearly out-of-pocket maximum.",
                "Open enrollment runs Nov 1 to Jan 15. Losing other coverage opens a 60-day special enrollment window.",
            ],
            matches: { $0.insurance.contains(.none) && $0.age == .under65 }
        ),
        Benefit(
            title: "FMLA job-protected leave",
            summary: "Up to 12 weeks of unpaid, job-protected leave per year for treatment, including intermittent leave for dialysis sessions. Applies to employers with 50+ staff after a year on the job.",
            howToApply: "Ask HR for FMLA paperwork; your nephrologist completes the medical certification.",
            symbol: "briefcase.fill",
            details: [
                "Take leave in small pieces, like a few hours for each dialysis session.",
                "Your employer keeps your health insurance going while you're on leave.",
                "You get the same or an equal job when you return.",
                "Also covers recovery from transplant surgery, or caring for a spouse, child or parent with kidney disease.",
                "Some states add paid family and medical leave on top of FMLA.",
            ],
            matches: { $0.work == .working }
        ),
        Benefit(
            title: "ADA workplace accommodations",
            summary: "Your employer must offer reasonable accommodations, like schedule changes for dialysis or remote work.",
            howToApply: "Request accommodations in writing through HR. The Job Accommodation Network (askjan.org) can help.",
            symbol: "person.2.fill",
            details: [
                "Common accommodations: a flexible schedule around dialysis, remote work, breaks for PD exchanges, a fridge for medications, parking near the door.",
                "Your employer can't fire you or refuse to hire you because of kidney disease.",
                "Applies to employers with 15 or more staff.",
                "If you're denied, you can file a complaint with the EEOC, usually within 180 days.",
            ],
            matches: { $0.work == .working }
        ),
        Benefit(
            title: "VA health care",
            summary: "Veterans can get dialysis, transplant care and medications through VA, and may qualify for disability compensation.",
            howToApply: "Apply at va.gov/health-care or call 1-877-222-8387.",
            symbol: "star.fill",
            details: [
                "Dialysis at a VA center, or at a local clinic through VA Community Care.",
                "Transplant care at VA transplant centers, including travel and lodging for you and a helper.",
                "Beneficiary Travel pays mileage or arranges rides to VA appointments if you qualify.",
                "Low or no copays on medications.",
                "Kidney disease linked to service, such as from toxic exposures, can qualify for monthly disability compensation.",
            ],
            matches: { $0.veteran == true }
        ),
        Benefit(
            title: "SNAP & utility assistance (LIHEAP)",
            summary: "Food benefits and help with heating and cooling bills for low-income households. Medical expenses can raise your SNAP amount.",
            howToApply: "Apply through your state's benefits portal, or call 2-1-1.",
            symbol: "cart.fill",
            details: [
                "If you're 60+ or disabled, medical costs over $35 a month (including rides to dialysis) can raise your SNAP amount.",
                "LIHEAP helps pay heating and cooling bills, and emergency help if you're about to be shut off.",
                "Many states protect you from utility shutoff if a doctor certifies a medical need, such as home dialysis.",
                "Lifeline gives a monthly discount on phone or internet service.",
            ],
            matches: { $0.income == .low }
        ),
        Benefit(
            title: "Rides to dialysis",
            summary: "Medicaid, many Medicare Advantage plans, the VA and local programs can get you to dialysis and back.",
            howToApply: "Call the member number on your insurance card and ask for transportation benefits, or ask your dialysis social worker.",
            symbol: "car.fill",
            details: [
                "Medicaid: free non-emergency rides to dialysis and appointments. Book a few days ahead; wheelchair vans are available.",
                "Medicaid: if a friend or family member drives you, you may get mileage paid back.",
                "Medicare Advantage: many plans include a set number of rides to medical appointments each year.",
                "Original Medicare: pays for ambulance rides only when medically needed, not routine trips to dialysis.",
                "VA: Beneficiary Travel pays mileage or arranges rides for eligible veterans.",
                "Local paratransit and AKF Safety Net grants can fill the gaps.",
            ],
            matches: { $0.stage == .dialysis }
        ),
    ]

    static func matching(_ answers: BenefitsAnswers) -> [Benefit] {
        all.filter { $0.matches(answers) }
    }

    /// Smallest check that fails if the rules break. Called from an `assert` at launch in Debug builds.
    static func selfCheck() -> Bool {
        var a = BenefitsAnswers()
        guard !a.isComplete else { return false }
        a.age = .under65; a.stage = .dialysis; a.work = .unableToWork; a.income = .low
        a.insurance = [.none]; a.workCredits = true; a.veteran = false
        let titles = matching(a).map(\.title)
        return a.isComplete
            && titles.contains("Medicare through ESRD")
            && titles.contains("Social Security Disability Insurance (SSDI)")
            && titles.contains("Medicaid")
            && !titles.contains("VA health care")
            && !titles.contains("FMLA job-protected leave")
    }
}

// MARK: - Entry point

/// Insurance tab: results if the questionnaire has been completed, the questionnaire otherwise.
struct BenefitsView: View {
    @Environment(AppState.self) private var state
    @State private var editing: BenefitsAnswers?

    var body: some View {
        NavigationStack {
            Group {
                if let editing {
                    BenefitsQuestionnaire(answers: editing) { done in
                        state.benefitsAnswers = done
                        self.editing = nil
                    }
                } else if let answers = state.benefitsAnswers {
                    BenefitsResults(answers: answers,
                                    edit: { editing = answers },
                                    restart: { editing = BenefitsAnswers() })
                } else {
                    BenefitsQuestionnaire(answers: BenefitsAnswers()) { state.benefitsAnswers = $0 }
                }
            }
            .screenBackground()
            // The stack is only for pushing a benefit's detail; the root needs no bar.
            .toolbar(.hidden, for: .navigationBar)
        }
        .animation(.easeInOut(duration: 0.25), value: editing == nil)
    }
}

// MARK: - Questionnaire

private struct BenefitsQuestionnaire: View {
    @State var answers: BenefitsAnswers
    var finish: (BenefitsAnswers) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                SectionHeader(title: "Your benefits",
                              subtitle: "Seven quick questions. Nothing here leaves your phone.")
                    .padding(.top, 26)

                question("How old are you?", $answers.age,
                         [(.under65, "Under 65"), (.over65, "65 or older")])
                question("Where are you with your kidney disease?", $answers.stage,
                         [(.early, "CKD stage 1–3"), (.late, "CKD stage 4–5, not on dialysis"),
                          (.dialysis, "On dialysis"), (.transplant, "Kidney transplant")])
                question("Are you working?", $answers.work,
                         [(.working, "Yes, employed"), (.unableToWork, "No, my health stops me"),
                          (.retired, "Retired"), (.notWorking, "No, other reasons")])
                question("Household income per year?", $answers.income,
                         [(.low, "Under $25,000"), (.lowerMiddle, "$25,000 – $45,000"),
                          (.middle, "$45,000 – $80,000"), (.high, "Over $80,000")])
                multiQuestion("What health insurance do you have? Pick all that apply.", $answers.insurance,
                              [(.employer, "Through an employer"), (.marketplace, "Marketplace / ACA plan"),
                               (.medicare, "Medicare"), (.medicaid, "Medicaid"), (.none, "None")])
                question("Have you (or a spouse or parent) worked and paid Social Security taxes for about 10 years?",
                         $answers.workCredits, [(true, "Yes"), (false, "No / not sure")])
                question("Are you a U.S. military veteran?", $answers.veteran,
                         [(true, "Yes"), (false, "No")])

                VStack(alignment: .leading, spacing: 10) {
                    Text("Anything else we should know?")
                        .font(Theme.cardTitle).foregroundStyle(Theme.ink)
                    TextField("Optional, e.g. I care for a child, I live in Texas…",
                              text: $answers.note, axis: .vertical)
                        .lineLimit(3...6)
                        .padding(12)
                        .background(Theme.paper.opacity(0.5),
                                    in: RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()

                PrimaryButton(title: "See my benefits", systemImage: "sparkles",
                              isEnabled: answers.isComplete) { finish(answers) }
                    .padding(.top, 4)
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func question<T: Equatable>(_ title: String, _ selection: Binding<T?>,
                                        _ options: [(T, String)]) -> some View {
        card(title) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                ChoiceRow(label: option.1, selected: selection.wrappedValue == option.0) {
                    selection.wrappedValue = option.0
                }
            }
        }
    }

    private func multiQuestion(_ title: String, _ selection: Binding<Set<BenefitsAnswers.Insurance>>,
                               _ options: [(BenefitsAnswers.Insurance, String)]) -> some View {
        card(title) {
            ForEach(options, id: \.0) { option in
                ChoiceRow(label: option.1, selected: selection.wrappedValue.contains(option.0)) {
                    var set = selection.wrappedValue
                    if set.contains(option.0) {
                        set.remove(option.0)
                    } else {
                        // "None" is exclusive; everything else combines.
                        if option.0 == .none || set.contains(.none) { set = [] }
                        set.insert(option.0)
                    }
                    selection.wrappedValue = set
                }
            }
        }
    }

    private func card<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Theme.cardTitle).foregroundStyle(Theme.ink)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .sensoryFeedback(.selection, trigger: answers)
    }
}

private struct ChoiceRow: View {
    var label: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? Theme.brand : Theme.inkMuted)
                Text(label)
                    .font(.body)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Results

private struct BenefitsResults: View {
    var answers: BenefitsAnswers
    var edit: () -> Void
    var restart: () -> Void

    private var benefits: [Benefit] { BenefitsRules.matching(answers) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                HStack(alignment: .center) {
                    SectionHeader(title: "Your benefits",
                                  subtitle: "\(benefits.count) programs you may qualify for.")
                    Kidney(kind: .pink, height: 60, tilt: -8)
                }
                .padding(.top, 26)

                if benefits.isEmpty {
                    EmptyState(title: "Nothing matched",
                               message: "Based on your answers we didn't find a program. A kidney social worker may still know of local help.")
                        .card()
                }

                ForEach(benefits) { benefit in
                    NavigationLink { BenefitDetail(benefit: benefit) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Label(benefit.title, systemImage: benefit.symbol)
                                    .font(Theme.cardTitle)
                                    .foregroundStyle(Theme.brand)
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Theme.inkMuted)
                            }
                            Text(benefit.summary)
                                .font(.subheadline)
                                .foregroundStyle(Theme.ink)
                            Text("\(benefit.details.count) things it covers")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Theme.inkSoft)
                        }
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                    .buttonStyle(PressableButtonStyle())
                }

                if !answers.note.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Your note").font(Theme.cardTitle).foregroundStyle(Theme.ink)
                        Text(answers.note).font(.subheadline).foregroundStyle(Theme.inkSoft)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }

                Text("This is a starting point, not legal or financial advice. Eligibility rules change and vary by state; confirm with a social worker or the program itself.")
                    .font(.caption)
                    .foregroundStyle(Theme.inkMuted)

                PrimaryButton(title: "Change my answers", systemImage: "pencil", action: edit)
                Button("Start over", action: restart)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.brand)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.bottom, 32)
        }
    }
}

// MARK: - Detail

private struct BenefitDetail: View {
    var benefit: Benefit

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: benefit.symbol)
                        .font(.largeTitle)
                        .foregroundStyle(Theme.brand)
                    Text(benefit.title)
                        .font(.title2.bold())
                        .foregroundStyle(Theme.ink)
                    Text(benefit.summary)
                        .font(.body)
                        .foregroundStyle(Theme.inkSoft)
                }
                .padding(.top, 8)

                VStack(alignment: .leading, spacing: 12) {
                    Text("What you can get").font(Theme.cardTitle).foregroundStyle(Theme.ink)
                    ForEach(benefit.details, id: \.self) { detail in
                        Label {
                            Text(detail).font(.subheadline).foregroundStyle(Theme.ink)
                        } icon: {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.brand)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()

                VStack(alignment: .leading, spacing: 6) {
                    Text("How to apply").font(Theme.cardTitle).foregroundStyle(Theme.ink)
                    Text(benefit.howToApply).font(.subheadline).foregroundStyle(Theme.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()

                Text("Rules change and vary by state; confirm with a social worker or the program itself.")
                    .font(.caption)
                    .foregroundStyle(Theme.inkMuted)
            }
            .padding(.horizontal, Theme.screenPadding)
            .padding(.bottom, 32)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}
