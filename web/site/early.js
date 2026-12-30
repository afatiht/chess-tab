// İlk boyamadan önce: geçen seferki temanın zemini, açılışta renk sıçramasın.
try {
  const color = localStorage.getItem("chesstab-zemin");
  if (/^[0-9A-F]{6}$/i.test(color ?? "")) {
    const [r, g, b] = [0, 2, 4].map((at) => parseInt(color.slice(at, at + 2), 16));
    document.documentElement.style.setProperty("--background", `#${color}`);
    document.documentElement.style.setProperty("--text", r * 0.299 + g * 0.587 + b * 0.114 > 140 ? "#3B2417" : "#F8ECDA");
    document.querySelector("meta[name=theme-color]").content = `#${color}`;
  }
} catch { /* depolama kapalı */ }
