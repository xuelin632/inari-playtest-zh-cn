using System;
using System.Collections.Generic;
using System.IO;
using Newtonsoft.Json;
using TMPro;
using UnityEngine;
using UnityEngine.AddressableAssets;
using UnityEngine.Localization;
using UnityEngine.Localization.Settings;
using UnityEngine.Localization.Tables;
using UnityEngine.ResourceManagement.AsyncOperations;

[assembly: System.Reflection.AssemblyMetadata("CatalogLayout", "8894f5b98093c4631b539f09e4a5eafc481dc24c50013c704a33") ]

namespace InariChinese
{
    public sealed class Row { public long id; public string key; public string text; public bool smart; }
    public sealed class TableData { public string name; public string guid; public Row[] rows; }
    public sealed class TranslationData { public TableData[] tables; public TableData fonts; }

    public static class Patch
    {
        public const string Code = "zh-Hans";
        static bool initialized;
        static TMP_FontAsset font;
        static readonly Dictionary<string, LocalizationTable> tables = new Dictionary<string, LocalizationTable>();
        public static string DefaultLanguage()
        {
            switch (Application.systemLanguage)
            {
                case SystemLanguage.Korean: return "ko";
                case SystemLanguage.Chinese:
                case SystemLanguage.ChineseSimplified:
                case SystemLanguage.ChineseTraditional: return Code;
                default: return "en";
            }
        }
        public static void Ensure()
        {
            if (initialized) return;
            try
            {
                var data = JsonConvert.DeserializeObject<TranslationData>(File.ReadAllText(Path.Combine(Application.streamingAssetsPath, "InariChinese/zh-Hans.json")));
                foreach (var spec in data.tables)
                {
                    var table = ScriptableObject.CreateInstance<StringTable>();
                    table.name = spec.name + "_" + Code;
                    table.SharedData = CreateShared(spec);
                    table.LocaleIdentifier = new LocaleIdentifier(Code);
                    foreach (var row in spec.rows)
                    {
                        var entry = table.AddEntry(row.id, row.text);
                        entry.IsSmart = row.smart;
                    }
                    Keep(table);
                    tables[spec.name] = table;
                }
                font = TMP_FontAsset.CreateFontAsset("Microsoft YaHei", "Regular", 60);
                if (font == null) font = TMP_FontAsset.CreateFontAsset("SimSun", "Regular", 60);
                if (font == null) throw new InvalidOperationException("Windows Chinese font is unavailable.");
                font.name = "INARI Simplified Chinese";
                font.isMultiAtlasTexturesEnabled = true;
                Keep(font);
                Keep(font.material);
                foreach (var texture in font.atlasTextures) Keep(texture);
                if (TMP_Settings.fallbackFontAssets != null && !TMP_Settings.fallbackFontAssets.Contains(font))
                    TMP_Settings.fallbackFontAssets.Add(font);
                var fontTable = ScriptableObject.CreateInstance<AssetTable>();
                fontTable.name = "FontTable_" + Code;
                fontTable.SharedData = CreateShared(data.fonts);
                fontTable.LocaleIdentifier = new LocaleIdentifier(Code);
                foreach (var row in data.fonts.rows) fontTable.AddEntry(row.id, "").SetAssetOverride(font);
                Keep(fontTable);
                tables["FontTable"] = fontTable;
                var provider = new ChineseTableProvider();
                provider.previousStrings = LocalizationSettings.StringDatabase.TableProvider;
                provider.previousAssets = LocalizationSettings.AssetDatabase.TableProvider;
                LocalizationSettings.StringDatabase.TableProvider = provider;
                LocalizationSettings.AssetDatabase.TableProvider = provider;
                var locale = Locale.CreateLocale(Code);
                locale.LocaleName = "简体中文";
                locale.SortOrder = 2;
                Keep(locale);
                LocalizationSettings.AvailableLocales.AddLocale(locale);
                initialized = true;
                Debug.Log("[InariChinese] Ready: 6 Chinese tables, " + Code + ", Windows Chinese font.");
            }
            catch (Exception ex) { Debug.LogError("[InariChinese] Initialization failed: " + ex); throw; }
        }
        static SharedTableData CreateShared(TableData spec)
        {
            var shared = ScriptableObject.CreateInstance<SharedTableData>();
            JsonUtility.FromJsonOverwrite("{\"m_TableCollectionName\":\"" + spec.name + "\",\"m_TableCollectionNameGuidString\":\"" + spec.guid + "\"}", shared);
            shared.OnAfterDeserialize();
            foreach (var row in spec.rows) shared.AddKey(row.key, row.id);
            Keep(shared);
            return shared;
        }
        static void Keep(UnityEngine.Object obj) { if (obj != null) obj.hideFlags = HideFlags.HideAndDontSave; }
        sealed class ChineseTableProvider : ITableProvider
        {
            public ITableProvider previousStrings, previousAssets;
            public AsyncOperationHandle<TTable> ProvideTableAsync<TTable>(string name, Locale locale) where TTable : LocalizationTable
            {
                LocalizationTable value;
                if (locale.Identifier.Code == Code && tables.TryGetValue(name, out value))
                {
                    var assets = value as AssetTable;
                    if (assets != null)
                        foreach (var entry in assets.Values) entry.SetAssetOverride(font);
                    return Addressables.ResourceManager.CreateCompletedOperation((TTable)value, null);
                }
                var previous = typeof(TTable) == typeof(StringTable) ? previousStrings : previousAssets;
                return previous == null ? default(AsyncOperationHandle<TTable>) : previous.ProvideTableAsync<TTable>(name, locale);
            }
        }
    }
}
