.pragma library

// Web search engines for the launcher's "?" search. Settings →
// Applications lists them; launcher.searchUrl holds the chosen address,
// with "%s" standing for the typed words.
var list = [
    { id: "startpage", name: "Startpage", url: "https://www.startpage.com/sp/search?query=%s" },
    { id: "duckduckgo", name: "DuckDuckGo", url: "https://duckduckgo.com/?q=%s" },
    { id: "google", name: "Google", url: "https://www.google.com/search?q=%s" },
    { id: "bing", name: "Bing", url: "https://www.bing.com/search?q=%s" },
    { id: "brave", name: "Brave Search", url: "https://search.brave.com/search?q=%s" },
    { id: "ecosia", name: "Ecosia", url: "https://www.ecosia.org/search?q=%s" },
    { id: "qwant", name: "Qwant", url: "https://www.qwant.com/?q=%s" },
    { id: "yahoo", name: "Yahoo", url: "https://search.yahoo.com/search?p=%s" },
    { id: "kagi", name: "Kagi", url: "https://kagi.com/search?q=%s" }
];

var fallback = list[0].url;

// The engine for an address, or null for one typed into config.json.
function byUrl(url) {
    for (var i = 0; i < list.length; i++) {
        if (list[i].url === url)
            return list[i];
    }
    return null;
}
