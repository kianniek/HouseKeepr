package com.kianhamidi.housekeepr

import android.appwidget.AppWidgetManager
import android.content.Context
import android.text.TextPaint
import kotlin.math.max

/**
 * Computed display text and badge configuration for a scrollable shopping list widget row.
 */
internal data class WidgetRowLayout(
    val displayText: String,
    val badgeText: String?,
    val maxLines: Int
)

/**
 * Adaptive 4-step text + quantity-pill layout helper for `shopping_list_item.xml`.
 *
 * Fallback order:
 * 1. 1 line + full badge (e.g. "2 pakken")
 * 2. 1 line + dropped-suffix badge (e.g. "2", or null/hidden when qty <= 1)
 * 3. 2 lines + full badge (if it fits cleanly on 2 lines)
 * 4. 2 lines + dropped-suffix badge (ellipsizes on line 2 if still too long)
 *
 * Word breaks prefer spaces, then punctuation (`-`, `/`, `&`, `+`), then a curated
 * Dutch/English grocery stem reference list with a minimum fragment length so short
 * single syllables are never orphaned.
 */
internal object WidgetRowTextLayout {
    private const val DEFAULT_WIDGET_WIDTH_DP = 250f
    // 20dp ListView horizontal padding (10+10) + 40dp checkbox area + 8dp safety margin
    private const val ROW_FIXED_CHROME_DP = 68f
    private const val BADGE_MIN_WIDTH_DP = 24f
    private const val BADGE_HORIZONTAL_PADDING_DP = 18f
    private const val BADGE_START_MARGIN_DP = 8f
    private const val MIN_WORD_FRAGMENT_CHARS = 3

    private val PUNCTUATION_BREAK_CHARS = charArrayOf('-', '/', '&', '+')

    /**
     * Curated Dutch & English grocery word stems/tokens that are safe to break
     * across lines with a hyphen (matching either as a prefix boundary or suffix boundary).
     */
    private val SAFE_BREAK_TOKENS = listOf(
        // Longer stems first for more natural splits
        "yoghurt", "chocola", "choco", "tomaten", "aardappel", "groente",
        "kruiden", "koffie", "schoon", "boter", "sinaas", "komkom",
        "spaghet", "bloem", "peper", "suiker", "water", "pinda",
        "brood", "melk", "kaas", "chips", "appel", "aard", "kip",
        "straw", "blue", "black", "rasp", "grape", "pine", "avoca",
        "cucu", "cauli", "brus", "mush", "cinn", "ginger", "butter",
        "cheese", "cream", "sauce", "bread", "juice", "flour", "sugar",
        "pepper", "tomato", "potato", "chicken", "pasta", "lemon", "orange",
        "soep", "saus", "koek", "thee", "olie", "azijn", "bonen", "blokjes",
        "reep", "zak", "stuk", "appelen", "bessen", "noot", "noten",
        "ham", "worst", "room", "zout", "rijst", "deeg", "sap", "mix"
    )

    private data class WrapAttempt(
        val text: String,
        val fits: Boolean
    )

    fun computeAvailableRowWidthPx(
        context: Context,
        appWidgetId: Int,
        density: Float
    ): Float {
        val minWidthDp = if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
            try {
                val options = AppWidgetManager.getInstance(context).getAppWidgetOptions(appWidgetId)
                val reported = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
                if (reported > 0) reported.toFloat() else DEFAULT_WIDGET_WIDTH_DP
            } catch (_: Exception) {
                DEFAULT_WIDGET_WIDTH_DP
            }
        } else {
            DEFAULT_WIDGET_WIDTH_DP
        }
        return max(48f, (minWidthDp - ROW_FIXED_CHROME_DP) * density)
    }

    fun resolve(
        name: String,
        quantity: Double,
        unit: String?,
        rowContentWidthPx: Float,
        namePaint: TextPaint,
        badgePaint: TextPaint,
        density: Float
    ): WidgetRowLayout {
        val trimmedName = name.trim()
        val fullBadge = formatBadge(quantity, unit)
        val shortBadge = formatBadge(quantity, null)

        val fullAvailablePx = max(
            24f,
            rowContentWidthPx - measureBadgeReservedWidthPx(fullBadge, badgePaint, density)
        )
        val shortAvailablePx = max(
            24f,
            rowContentWidthPx - measureBadgeReservedWidthPx(shortBadge, badgePaint, density)
        )

        // Step 1: 1 line + full badge
        if (namePaint.measureText(trimmedName) <= fullAvailablePx) {
            return WidgetRowLayout(trimmedName, fullBadge, maxLines = 1)
        }

        // Step 2: 1 line + dropped-suffix badge (hidden if qty <= 1)
        if (shortBadge != fullBadge && namePaint.measureText(trimmedName) <= shortAvailablePx) {
            return WidgetRowLayout(trimmedName, shortBadge, maxLines = 1)
        }

        // Step 3: 2 lines + full badge (only if it fits cleanly without ellipsis)
        val wrappedFull = wrapToTwoLines(trimmedName, fullAvailablePx, namePaint)
        if (wrappedFull.fits) {
            return WidgetRowLayout(wrappedFull.text, fullBadge, maxLines = 2)
        }

        // Step 4: 2 lines + dropped-suffix badge (ellipsize on line 2 if still too long)
        val wrappedShort = if (shortBadge != fullBadge) {
            wrapToTwoLines(trimmedName, shortAvailablePx, namePaint)
        } else {
            wrappedFull
        }
        return WidgetRowLayout(wrappedShort.text, shortBadge, maxLines = 2)
    }

    private fun formatBadge(quantity: Double, unit: String?): String? {
        val cleanUnit = unit?.trim().orEmpty()
        if (cleanUnit.isEmpty() && quantity <= 1.0) return null
        val qtyText = if (quantity % 1.0 == 0.0) {
            quantity.toInt().toString()
        } else {
            quantity.toBigDecimal().stripTrailingZeros().toPlainString()
        }
        return if (cleanUnit.isNotEmpty()) "$qtyText $cleanUnit" else "×$qtyText"
    }

    private fun measureBadgeReservedWidthPx(
        badgeText: String?,
        badgePaint: TextPaint,
        density: Float
    ): Float {
        if (badgeText.isNullOrEmpty()) return 0f
        val minWidthPx = BADGE_MIN_WIDTH_DP * density
        val textWidthPx = badgePaint.measureText(badgeText) + BADGE_HORIZONTAL_PADDING_DP * density
        return max(minWidthPx, textWidthPx) + BADGE_START_MARGIN_DP * density
    }

    private fun wrapToTwoLines(
        text: String,
        maxWidthPx: Float,
        paint: TextPaint
    ): WrapAttempt {
        if (paint.measureText(text) <= maxWidthPx) {
            return WrapAttempt(text, fits = true)
        }

        // 1) Prefer splitting on whitespace, packing line 1 as full as possible
        val spaceAttempt = trySplitAtDelimiter(text, maxWidthPx, paint) { ch -> ch.isWhitespace() }
        if (spaceAttempt != null) {
            return spaceAttempt
        }

        // 2) Next try explicit punctuation separators (-, /, &, +), keeping separator on line 1
        val punctAttempt = trySplitAtDelimiter(
            text = text,
            maxWidthPx = maxWidthPx,
            paint = paint,
            keepDelimiterOnLine1 = true
        ) { ch -> ch in PUNCTUATION_BREAK_CHARS }
        if (punctAttempt != null) {
            return punctAttempt
        }

        // 3) Next try splitting a long single word at curated grocery stems/tokens
        val tokenAttempt = trySplitWithTokens(text, maxWidthPx, paint)
        if (tokenAttempt != null) {
            return tokenAttempt
        }

        // Fallback: let TextView wrap / ellipsize at maxLines = 2
        return WrapAttempt(text, fits = false)
    }

    private fun trySplitAtDelimiter(
        text: String,
        maxWidthPx: Float,
        paint: TextPaint,
        keepDelimiterOnLine1: Boolean = false,
        isDelimiter: (Char) -> Boolean
    ): WrapAttempt? {
        var bestFit: WrapAttempt? = null
        var bestFallback: WrapAttempt? = null

        for (i in 1 until text.length - 1) {
            if (!isDelimiter(text[i])) continue
            val line1End = if (keepDelimiterOnLine1) i + 1 else i
            val line1 = text.substring(0, line1End).trimEnd()
            val line2 = text.substring(i + 1).trimStart()
            if (line1.isEmpty() || line2.isEmpty()) continue
            if (paint.measureText(line1) > maxWidthPx) continue

            val combined = "$line1\n$line2"
            if (paint.measureText(line2) <= maxWidthPx) {
                // Keep scanning so line 1 is packed as full as possible while both lines fit
                bestFit = WrapAttempt(combined, fits = true)
            } else {
                bestFallback = WrapAttempt(combined, fits = false)
            }
        }
        return bestFit ?: bestFallback
    }

    private fun trySplitWithTokens(
        text: String,
        maxWidthPx: Float,
        paint: TextPaint
    ): WrapAttempt? {
        val lower = text.lowercase()
        val candidateIndices = linkedSetOf<Int>()

        for (token in SAFE_BREAK_TOKENS) {
            var searchFrom = 0
            while (true) {
                val idx = lower.indexOf(token, searchFrom)
                if (idx < 0) break
                val afterIdx = idx + token.length
                if (isValidFragmentSplit(text, idx)) candidateIndices.add(idx)
                if (isValidFragmentSplit(text, afterIdx)) candidateIndices.add(afterIdx)
                searchFrom = idx + 1
            }
        }

        var bestFit: WrapAttempt? = null
        var bestFallback: WrapAttempt? = null

        for (splitIdx in candidateIndices.sorted()) {
            val left = text.substring(0, splitIdx).trimEnd()
            val right = text.substring(splitIdx).trimStart()
            if (!isValidFragmentSplit(left, right)) continue
            val line1 = "$left-"
            if (paint.measureText(line1) > maxWidthPx) continue

            val combined = "$line1\n$right"
            if (paint.measureText(right) <= maxWidthPx) {
                bestFit = WrapAttempt(combined, fits = true)
            } else {
                bestFallback = WrapAttempt(combined, fits = false)
            }
        }
        return bestFit ?: bestFallback
    }

    private fun isValidFragmentSplit(text: String, splitIdx: Int): Boolean {
        return splitIdx >= MIN_WORD_FRAGMENT_CHARS &&
            text.length - splitIdx >= MIN_WORD_FRAGMENT_CHARS &&
            text[splitIdx - 1].isLetterOrDigit() &&
            text[splitIdx].isLetterOrDigit()
    }

    private fun isValidFragmentSplit(left: String, right: String): Boolean {
        return left.length >= MIN_WORD_FRAGMENT_CHARS && right.length >= MIN_WORD_FRAGMENT_CHARS
    }
}
