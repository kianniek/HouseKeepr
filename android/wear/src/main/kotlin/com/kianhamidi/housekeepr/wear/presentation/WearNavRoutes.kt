package com.kianhamidi.housekeepr.wear.presentation

/**
 * Canonical Wear OS navigation routes matching `docs/wear_os_companion_plan.md` (`S0`–`S12`).
 */
object WearNavRoutes {
    const val HUB = "s0_hub"
    const val SHOPPING_LIST = "s1_shopping_list"
    const val SHOPPING_ADD_QTY = "s2_shopping_add_qty"
    const val SHOPPING_ADD_QTY_ARG = "s2_shopping_add_qty/{itemId}"
    const val OPENGYM_PICKER = "s3_opengym_picker"
    const val OPENGYM_ACTIVE_SET = "s4_opengym_active_set"
    const val OPENGYM_REST_TIMER = "s5_opengym_rest_timer"
    const val OPENGYM_SESSION_CONTROLS = "s6_opengym_session_controls"
    const val COFFEE_PICKER = "s7_coffee_picker"
    const val COFFEE_YIELD = "s8_coffee_yield"
    const val COFFEE_BREW = "s9_coffee_brew"
    const val FOOD_RING = "s10_food_ring"
    const val FOOD_QUICK_LOG = "s11_food_quick_log"
    const val FOOD_PORTION = "s12_food_portion/{foodId}"

    fun shoppingQtyRoute(itemId: String): String = "s2_shopping_add_qty/$itemId"
    fun foodPortionRoute(foodId: String): String = "s12_food_portion/$foodId"
}
