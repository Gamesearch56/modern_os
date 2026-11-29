.pragma library

// Snapper lists the oldest snapshot first. The backup page leads
// with the one just taken.
function newestFirst(rows) {
    const out = (rows || []).slice();
    out.sort((a, b) => {
        const na = Number(a && a.number);
        const nb = Number(b && b.number);
        if (!isNaN(na) && !isNaN(nb) && na !== nb)
            return nb - na;
        return String((b && b.date) || "").localeCompare(String((a && a.date) || ""));
    });
    return out;
}
