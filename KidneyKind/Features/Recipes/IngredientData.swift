import Foundation

/// Emoji lookup and quick-add suggestions for the Recipes tab.
enum IngredientData {
    static let fallback = "🧺"

    /// Kidney-friendly quick-add ideas, in display order.
    static let pantryIdeas = [
        "chicken", "eggs", "white rice", "pasta", "cauliflower", "cabbage", "bell pepper", "onion",
        "garlic", "cucumber", "green beans", "carrots", "zucchini", "apple", "blueberries", "grapes",
        "pineapple", "lemon", "olive oil", "white bread", "turkey", "cod", "shrimp", "oats",
    ]

    struct MealType: Identifiable {
        let label: String
        /// Value sent to the edge function; nil = any meal.
        let value: String?
        let symbol: String?
        var id: String { label }
    }

    static let mealTypes: [MealType] = [
        MealType(label: "Any", value: nil, symbol: nil),
        MealType(label: "Breakfast", value: "breakfast", symbol: "sunrise.fill"),
        MealType(label: "Lunch", value: "lunch", symbol: "sun.max.fill"),
        MealType(label: "Dinner", value: "dinner", symbol: "moon.stars.fill"),
        MealType(label: "Snack", value: "snack", symbol: "leaf.fill"),
    ]

    /// Case-insensitive lookup with singular/plural and substring fallbacks.
    static func emoji(for name: String) -> String {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !n.isEmpty else { return fallback }
        if let hit = table[n] { return hit }
        for (suffix, replacement) in [("ies", "y"), ("es", ""), ("s", "")] where n.hasSuffix(suffix) {
            if let hit = table[String(n.dropLast(suffix.count)) + replacement] { return hit }
        }
        // Key inside the input: longest wins so "bell pepper" beats "pepper".
        if let best = table.keys.filter({ n.contains($0) }).max(by: { $0.count < $1.count }) {
            return table[best] ?? fallback
        }
        // Input inside a key ("chick" → chicken): shortest wins.
        if n.count >= 3, let best = table.keys.filter({ $0.contains(n) }).min(by: { $0.count < $1.count }) {
            return table[best] ?? fallback
        }
        return fallback
    }

    private static let table: [String: String] = [
        // Protein
        "chicken": "🍗", "turkey": "🦃", "beef": "🥩", "steak": "🥩", "pork": "🍖", "lamb": "🍖",
        "bacon": "🥓", "ham": "🍖", "sausage": "🌭", "fish": "🐟", "salmon": "🐟", "tuna": "🐟",
        "cod": "🐟", "tilapia": "🐟", "shrimp": "🍤", "prawn": "🍤", "crab": "🦀", "egg": "🥚",
        "tofu": "🥡", "bean": "🫘", "lentil": "🫘", "chickpea": "🫘", "hummus": "🫘", "peanut": "🥜",
        "nut": "🥜", "almond": "🌰", "walnut": "🌰",
        // Grains & starches
        "rice": "🍚", "white rice": "🍚", "couscous": "🍚", "quinoa": "🌾", "flour": "🌾", "pasta": "🍝",
        "spaghetti": "🍝", "noodle": "🍜", "bread": "🍞", "white bread": "🍞", "bagel": "🥯",
        "pita": "🫓", "tortilla": "🫓", "oat": "🥣", "oatmeal": "🥣", "cereal": "🥣", "corn": "🌽",
        "cornmeal": "🌽", "popcorn": "🍿", "cracker": "🍘", "pretzel": "🥨", "potato": "🥔",
        "sweet potato": "🍠",
        // Vegetables
        "onion": "🧅", "garlic": "🧄", "bell pepper": "🫑", "pepper": "🫑", "chili": "🌶️",
        "cucumber": "🥒", "zucchini": "🥒", "carrot": "🥕", "cauliflower": "🥦", "broccoli": "🥦",
        "cabbage": "🥬", "lettuce": "🥬", "kale": "🥬", "spinach": "🥬", "green bean": "🫛",
        "pea": "🫛", "asparagus": "🌱", "celery": "🌿", "mushroom": "🍄", "eggplant": "🍆",
        "tomato": "🍅", "squash": "🎃", "pumpkin": "🎃", "avocado": "🥑", "olive": "🫒",
        "olive oil": "🫒", "radish": "🌱", "beet": "🌱",
        // Fruit
        "apple": "🍎", "pear": "🍐", "grape": "🍇", "blueberry": "🫐", "strawberry": "🍓",
        "raspberry": "🍓", "cranberry": "🍒", "cherry": "🍒", "pineapple": "🍍", "lemon": "🍋",
        "lime": "🍋", "orange": "🍊", "banana": "🍌", "peach": "🍑", "watermelon": "🍉", "melon": "🍈",
        "mango": "🥭", "kiwi": "🥝", "coconut": "🥥",
        // Dairy & fats
        "butter": "🧈", "cheese": "🧀", "milk": "🥛", "yogurt": "🥛", "cream": "🥛", "ice cream": "🍦",
        "oil": "🫒",
        // Herbs, spices, pantry
        "herb": "🌿", "basil": "🌿", "parsley": "🌿", "cilantro": "🌿", "dill": "🌿", "mint": "🌿",
        "rosemary": "🌿", "thyme": "🌿", "oregano": "🌿", "ginger": "🫚", "cinnamon": "🍂",
        "paprika": "🌶️", "curry": "🍛", "honey": "🍯", "sugar": "🍬", "salt": "🧂", "vinegar": "🍶",
        "soy sauce": "🍶", "mustard": "🌭", "ketchup": "🍅",
        // Drinks
        "coffee": "☕", "tea": "🍵", "water": "💧", "juice": "🧃", "wine": "🍷", "beer": "🍺",
        // Prepared
        "burger": "🍔", "pizza": "🍕", "taco": "🌮", "sandwich": "🥪", "soup": "🍲", "salad": "🥗",
        "sushi": "🍣", "dumpling": "🥟", "chocolate": "🍫", "cookie": "🍪", "cake": "🍰",
        "pancake": "🥞", "waffle": "🧇", "croissant": "🥐", "muffin": "🧁", "fries": "🍟",
    ]
}
