# Freemium Feature Matrix

| Feature (`OrbitFeature`) | Initial tier | Notes |
|---|---|---|
| `basicMonitoring` | Free | CPU, RAM, swap, core system summary |
| `menuBarWidgets` | Free | Essential menu-bar readout and popover |
| `applicationSwitching` | Free | Running app switching & activation |
| `windowSwitching` | Free | Individual window switching (permission-aware) |
| `basicSnapping` | Free | Standard halves/quarters/center snapping |
| `clipboardHistory` | Free | Limited local clipboard history |
| `networkMonitoring` | Free | Live download/upload speeds & interface status |
| `batteryAnalytics` | Free | Battery state, percentage, cycle count & basic power info |
| `basicStorage` | Free | Storage overview & utilization |
| `advancedMonitoring` | Pro | Expanded monitoring customization & per-core deep views |
| `historicalAnalytics` | Pro | Extended local history & trends |
| `advancedProcessInsights` | Pro | Detailed process analytics |
| `customLayouts` | Pro | Visual custom window layout editor & saved zones |
| `advancedClipboard` | Pro | Extended retention, pinning & advanced management |
| `networkHistory` | Pro | Long-term network traffic history |
| `advancedStorage` | Pro | Deep categorized analyzer & safe cleanup workflows |
| `extendedCustomization` | Pro | Extended theme, menu-bar & shortcut customization |

Configured centrally in `ORBIT/Core/Entitlements/FeatureRegistry.swift` behind `EntitlementProviding` and `LicenseState`. No payment provider, account requirement, or pricing is hardcoded.
