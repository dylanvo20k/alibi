// AI/Live/JudgeSchemas.swift
// FoundationModels @Generable types for the judge. They never leave AI/Live; `values` maps them to plain types.
import Foundation
import FoundationModels

@Generable(description: "How well a piece of the detective's case is supported")
enum SupportGrade {
    case established, partial, unsupported
}

@Generable(description: "A judge's assessment of a detective's accusation")
struct JudgeAssessment {
    @Guide(description: "One or two sentences weighing the cited items against the accusation")
    var reasoning: String
    @Guide(description: "Do the cited items show the accused could have been at the scene?")
    var opportunity: SupportGrade
    @Guide(description: "Do the cited items show how the accused got access?")
    var means: SupportGrade
    @Guide(description: "Do the cited items show why the accused would do it?")
    var motive: SupportGrade
    @Guide(description: "Labels of cited items that do not help the case", .maximumCount(4))
    var irrelevantItems: [String]
    @Guide(description: "Two or three sentences to the detective. Use only facts from the prompt.")
    var summary: String
}

/// Named `JudgeStatementRelation` because Contracts already defines `StatementRelation`.
@Generable(description: "Whether two witness statements conflict")
enum JudgeStatementRelation {
    case contradict, consistent, unrelated
}

@Generable(description: "Comparison of two witness statements")
struct ContradictionAssessment {
    @Guide(description: "One sentence on what each statement asserts")
    var reasoning: String
    var relation: JudgeStatementRelation
    @Guide(description: "1 is a guess, 5 is certain", .range(1...5))
    var confidence: Int
    @Guide(description: "One sentence for the detective explaining the conflict or the lack of one")
    var explanation: String
}

extension SupportGrade {
    var support: Support {
        switch self {
        case .established: .established
        case .partial: .partial
        case .unsupported: .unsupported
        }
    }
}

extension JudgeAssessment {
    var values: JudgeAssessmentValues {
        JudgeAssessmentValues(
            reasoning: reasoning,
            opportunity: opportunity.support,
            means: means.support,
            motive: motive.support,
            irrelevantItems: irrelevantItems,
            summary: summary
        )
    }
}

extension ContradictionAssessment {
    var values: ContradictionValues {
        let r: StatementRelation = switch relation {
        case .contradict: .contradict
        case .consistent: .consistent
        case .unrelated: .unrelated
        }
        return ContradictionValues(reasoning: reasoning, relation: r, confidence: confidence, explanation: explanation)
    }
}
