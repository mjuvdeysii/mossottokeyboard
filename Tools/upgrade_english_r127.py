#!/usr/bin/env python3
"""R127: Upgrade Tools/data/english.txt with mainstream tech, workplace, consumer,
and education proper nouns, acronyms, and chat-realistic Zipf floors.

Idempotent and deterministic: preserves all existing higher Zipf scores and
canonical display forms, only adding missing everyday terms or upgrading display
casing / Zipf floor where mainstream bilingual usage warrants it.

Usage:
  python3 Tools/upgrade_english_r127.py Tools/data/english.txt
"""
import sys

# (key, min_zipf, canonical_display)
UPGRADES = [
    # Mainstream browsers, OS, devices & Apple/Google/Microsoft ecosystem
    ("safari", 4.55, "Safari"),
    ("chrome", 4.55, "Chrome"),
    ("firefox", 4.35, "Firefox"),
    ("android", 4.60, "Android"),
    ("macos", 4.35, "macOS"),
    ("ipados", 4.25, "iPadOS"),
    ("watchos", 4.20, "watchOS"),
    ("airdrop", 4.35, "AirDrop"),
    ("icloud", 4.45, "iCloud"),
    ("imessage", 4.30, "iMessage"),
    ("facetime", 4.30, "FaceTime"),
    ("macbook", 4.45, "MacBook"),
    ("imac", 4.30, "iMac"),
    ("homepod", 4.20, "HomePod"),
    ("powerpoint", 4.50, "PowerPoint"),
    ("onenote", 4.40, "OneNote"),
    ("outlook", 4.45, "Outlook"),
    ("onedrive", 4.35, "OneDrive"),
    ("sharepoint", 4.25, "SharePoint"),
    ("teams", 4.68, "teams"),
    ("zoom", 4.64, "zoom"),
    ("bluetooth", 4.55, "Bluetooth"),

    # Workplace, project management & engineering tools
    ("slack", 4.55, "Slack"),
    ("jira", 4.55, "Jira"),
    ("confluence", 4.35, "Confluence"),
    ("trello", 4.30, "Trello"),
    ("asana", 4.30, "Asana"),
    ("linear", 4.30, "Linear"),
    ("miro", 4.30, "Miro"),
    ("feishu", 4.35, "Feishu"),
    ("lark", 4.30, "Lark"),
    ("dingtalk", 4.30, "DingTalk"),
    ("linkedin", 4.50, "LinkedIn"),
    ("okr", 4.55, "OKR"),
    ("okrs", 4.35, "OKRs"),
    ("roi", 4.40, "ROI"),
    ("cto", 4.40, "CTO"),
    ("cfo", 4.35, "CFO"),
    ("coo", 4.30, "COO"),
    ("cmo", 4.30, "CMO"),
    ("ops", 4.30, "Ops"),
    ("saas", 4.35, "SaaS"),
    ("scrum", 4.40, "Scrum"),
    ("sprint", 4.40, "sprint"),
    ("standup", 4.35, "standup"),
    ("agenda", 4.35, "agenda"),
    ("deadline", 4.55, "deadline"),
    ("review", 4.60, "review"),
    ("feature", 4.55, "feature"),
    ("invoice", 4.40, "invoice"),
    ("receipt", 4.40, "receipt"),
    ("sheet", 4.80, "sheet"),
    ("chart", 4.70, "chart"),
    ("bug", 4.80, "bug"),
    ("bugs", 4.45, "bugs"),
    ("email", 5.79, "email"),

    # Developer, AI, cloud & hardware terms
    ("python", 4.60, "Python"),
    ("swift", 4.40, "Swift"),
    ("swiftui", 4.35, "SwiftUI"),
    ("kotlin", 4.30, "Kotlin"),
    ("typescript", 4.40, "TypeScript"),
    ("javascript", 4.45, "JavaScript"),
    ("golang", 4.30, "Golang"),
    ("rust", 4.35, "Rust"),
    ("docker", 4.55, "Docker"),
    ("kubernetes", 4.40, "Kubernetes"),
    ("redis", 4.40, "Redis"),
    ("nginx", 4.40, "Nginx"),
    ("postgres", 4.35, "Postgres"),
    ("mysql", 4.40, "MySQL"),
    ("mongodb", 4.30, "MongoDB"),
    ("kafka", 4.35, "Kafka"),
    ("graphql", 4.30, "GraphQL"),
    ("aws", 4.50, "AWS"),
    ("gcp", 4.40, "GCP"),
    ("azure", 4.40, "Azure"),
    ("cloudflare", 4.45, "Cloudflare"),
    ("vercel", 4.35, "Vercel"),
    ("supabase", 4.30, "Supabase"),
    ("firebase", 4.35, "Firebase"),
    ("openai", 4.50, "OpenAI"),
    ("deepseek", 4.40, "DeepSeek"),
    ("llm", 4.50, "LLM"),
    ("llms", 4.30, "LLMs"),
    ("rag", 4.30, "RAG"),
    ("mcp", 4.30, "MCP"),
    ("gpu", 4.45, "GPU"),
    ("cpu", 4.45, "CPU"),
    ("npu", 4.25, "NPU"),
    ("ssd", 4.40, "SSD"),
    ("oled", 4.40, "OLED"),
    ("hdr", 4.35, "HDR"),
    ("hdmi", 4.40, "HDMI"),
    ("nfc", 4.40, "NFC"),
    ("dns", 4.40, "DNS"),
    ("http", 4.45, "HTTP"),
    ("https", 4.45, "HTTPS"),
    ("yaml", 4.35, "YAML"),
    ("npm", 4.40, "npm"),
    ("git", 4.45, "Git"),
    ("ssh", 4.40, "SSH"),
    ("fps", 4.35, "FPS"),
    ("dpi", 4.35, "DPI"),
    ("esim", 4.35, "eSIM"),
    ("router", 4.45, "router"),
    ("charger", 4.40, "charger"),
    ("monitor", 4.50, "monitor"),
    ("keyboard", 4.55, "keyboard"),

    # Consumer, social, travel, shopping & education brands/apps
    ("uber", 4.60, "Uber"),
    ("airbnb", 4.50, "Airbnb"),
    ("spotify", 4.55, "Spotify"),
    ("instagram", 4.60, "Instagram"),
    ("tiktok", 4.60, "TikTok"),
    ("reddit", 4.55, "Reddit"),
    ("bilibili", 4.55, "Bilibili"),
    ("discord", 4.50, "Discord"),
    ("telegram", 4.50, "Telegram"),
    ("whatsapp", 4.50, "WhatsApp"),
    ("twitter", 4.55, "Twitter"),
    ("facebook", 4.55, "Facebook"),
    ("pinterest", 4.35, "Pinterest"),
    ("twitch", 4.35, "Twitch"),
    ("steam", 4.45, "Steam"),
    ("playstation", 4.40, "PlayStation"),
    ("xbox", 4.40, "Xbox"),
    ("costco", 4.55, "Costco"),
    ("uniqlo", 4.55, "Uniqlo"),
    ("muji", 4.45, "MUJI"),
    ("adidas", 4.55, "Adidas"),
    ("starbucks", 4.55, "Starbucks"),
    ("mcdonalds", 4.40, "McDonalds"),
    ("kfc", 4.45, "KFC"),
    ("stripe", 4.40, "Stripe"),
    ("mastercard", 4.35, "Mastercard"),
    ("duolingo", 4.55, "Duolingo"),
    ("coursera", 4.55, "Coursera"),
    ("udemy", 4.40, "Udemy"),
    ("edx", 4.30, "edX"),
    ("ted", 4.55, "TED"),
    ("kindle", 4.45, "Kindle"),
    ("canva", 4.45, "Canva"),
    ("photoshop", 4.45, "Photoshop"),
    ("illustrator", 4.35, "Illustrator"),
    ("premiere", 4.35, "Premiere"),
    ("coupon", 4.45, "coupon"),
    ("discount", 4.45, "discount"),
    ("package", 4.55, "package"),
    ("emoji", 4.50, "emoji"),
    ("logo", 4.55, "logo"),
]


def main() -> None:
    path = sys.argv[1] if len(sys.argv) > 1 else "Tools/data/english.txt"
    entries: dict[str, tuple[float, str]] = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) >= 3:
                entries[parts[0]] = (float(parts[1]), parts[2])

    added = 0
    updated = 0
    for key, min_zipf, disp in UPGRADES:
        if key not in entries:
            entries[key] = (min_zipf, disp)
            added += 1
        else:
            old_z, old_disp = entries[key]
            new_z = max(old_z, min_zipf)
            if new_z != old_z or disp != old_disp:
                entries[key] = (new_z, disp)
                updated += 1

    with open(path, "w", encoding="utf-8") as f:
        for key in sorted(entries):
            z, disp = entries[key]
            f.write(f"{key}\t{z:.2f}\t{disp}\n")

    print(f"Upgraded {path}: total={len(entries)} (+{added} added, {updated} updated)")


if __name__ == "__main__":
    main()
