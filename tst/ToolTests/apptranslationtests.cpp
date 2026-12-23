#include <gtest/gtest.h>

#include <QCoreApplication>
#include <QJsonObject>
#include <QTranslator>

#include "homeform.h"
#include "webtranslation.h"

// The app language on the translation files of this build: a regional language (pt_BR) lies over its base one
// (pt), string by string. The texts of the web pages are the sample: one call translates them all, and in
// English they are the source strings themselves.

// Not in a namespace: Q_INIT_RESOURCE declares the function of the resource where it is used
static void initTranslations() { Q_INIT_RESOURCE(translations); }

namespace {

QJsonObject textsIn(const QString &language) {
    homeform::loadAppTranslation(language);
    return WebTranslation::translations();
}

// The code of the voice, as homeform::speak() asks for it
QString voice() {
    return QCoreApplication::translate("homeform", "en", "TTS voice language");
}

class AppTranslation : public ::testing::Test {
  protected:
    void SetUp() override { initTranslations(); }
    // the other tests expect the source strings
    void TearDown() override { homeform::loadAppTranslation(QStringLiteral("en")); }
};

} // namespace

TEST_F(AppTranslation, RegionalLanguageTakesMissingStringsFromTheBaseOne) {
    QTranslator base;
    QTranslator regional;
    ASSERT_TRUE(base.load(QStringLiteral(":/translations/translations/qdomyos-zwift_pt.qm")));
    ASSERT_TRUE(regional.load(QStringLiteral(":/translations/translations/qdomyos-zwift_pt_BR.qm")));

    const QJsonObject source = textsIn(QStringLiteral("en"));
    const QJsonObject shown = textsIn(QStringLiteral("pt_BR"));
    ASSERT_FALSE(source.isEmpty());
    for (const QString &key : source.keys()) {
        const QString text = source.value(key).toString();
        QString expected = regional.translate("WebTranslations", text.toUtf8().constData());
        if (expected.isNull()) {
            expected = base.translate("WebTranslations", text.toUtf8().constData());
        }
        if (expected.isNull()) {
            expected = text;
        }
        EXPECT_EQ(expected, shown.value(key).toString()) << qPrintable(key);
    }
}

TEST_F(AppTranslation, ChangeOfLanguageLeavesNothingOfThePreviousOne) {
    const QJsonObject source = textsIn(QStringLiteral("en"));
    const QJsonObject portuguese = textsIn(QStringLiteral("pt"));
    const QJsonObject russian = textsIn(QStringLiteral("ru"));
    const QJsonObject brazilian = textsIn(QStringLiteral("pt_BR"));

    EXPECT_TRUE(source != portuguese);
    EXPECT_TRUE(russian == textsIn(QStringLiteral("ru")));
    EXPECT_TRUE(brazilian == textsIn(QStringLiteral("pt_BR")));
    EXPECT_TRUE(portuguese == textsIn(QStringLiteral("pt")));
    EXPECT_TRUE(brazilian == textsIn(QStringLiteral("pt-BR")));
    EXPECT_TRUE(source == textsIn(QStringLiteral("en")));
}

TEST_F(AppTranslation, RegionWithoutAFileShowsItsLanguage) {
    const QJsonObject german = textsIn(QStringLiteral("de"));
    EXPECT_TRUE(german == textsIn(QStringLiteral("de_AT")));
    EXPECT_EQ(QStringLiteral("de"), voice());
}

TEST_F(AppTranslation, VoiceIsOfTheRegionalLanguage) {
    const QStringList languages = {QStringLiteral("pt_BR"), QStringLiteral("zh_CN"), QStringLiteral("zh_TW"),
                                   QStringLiteral("ru"), QStringLiteral("en")};
    for (const QString &language : languages) {
        homeform::loadAppTranslation(language);
        EXPECT_EQ(language, voice());
    }
    homeform::loadAppTranslation(QStringLiteral("pt"));
    EXPECT_EQ(QStringLiteral("pt_PT"), voice());
}

TEST_F(AppTranslation, RegionalLanguageIsOfferedWithItsBaseOne) {
    const QStringList languages = homeform::translatedLanguages();
    ASSERT_TRUE(languages.contains(QStringLiteral("pt")));
    EXPECT_TRUE(languages.contains(QStringLiteral("pt_BR")));
}
