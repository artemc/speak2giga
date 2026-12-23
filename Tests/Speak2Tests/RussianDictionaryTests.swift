import XCTest
@testable import Speak2

final class RussianDictionaryTests: XCTestCase {
    private func apply(_ word: String, aliases: [String] = [], pronunciation: String? = nil, to text: String) -> String {
        let entry = DictionaryEntry(word: word, pronunciation: pronunciation, language: .russian, aliases: aliases)
        return DictionaryProcessor().process(text, using: [entry], language: .russian)
    }

    func testUnrelatedWordsWithSameFirstLetterAreKept() {
        // All of these share the Soundex code of "Кубер"
        let text = "Кошка купила корма, а кубик упал."
        XCTAssertEqual(apply("Кубер", to: text), text)
    }

    func testCaseEndingsAreKept() {
        let text = "Мы были в Москве, под Москвой и писали Кубернетесу."
        XCTAssertEqual(apply("Москва", to: text), text)
        XCTAssertEqual(apply("Кубернетес", to: text), text)
    }

    func testMisspellingIsCorrected() {
        XCTAssertEqual(apply("Кубернетес", to: "Запусти Кубирнетес, пожалуйста."), "Запусти Кубернетес, пожалуйста.")
    }

    func testAliasIsReplaced() {
        XCTAssertEqual(apply("Гигачат", aliases: ["гига чат"], to: "Спроси гига чат об этом"), "Спроси Гигачат об этом")
    }

    func testCyrillicPronunciationProducesLatinWord() {
        XCTAssertEqual(
            apply("Kubernetes", pronunciation: "кубернетес", to: "Разверни это в кубернетесе."),
            "Разверни это в Kubernetes."
        )
    }

    func testLatinMatchingStillWorksInRussianText() {
        XCTAssertEqual(apply("Kubernetes", to: "Разверни в Kubernetis сейчас"), "Разверни в Kubernetes сейчас")
    }

    @MainActor
    func testSelectedLanguageSurvivesRelaunch() {
        let key = DictionaryState.languageKey
        let saved = UserDefaults.standard.object(forKey: key)
        defer { UserDefaults.standard.set(saved, forKey: key) }

        DictionaryState().selectedLanguage = .russian
        XCTAssertEqual(DictionaryState().selectedLanguage, .russian)
    }
}
