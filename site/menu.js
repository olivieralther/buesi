// Handy-Menü: schliesst nach Klick auf einen Link, ausserhalb oder mit Escape.
document.querySelectorAll('details.menu').forEach(function (m) {
  m.querySelectorAll('a').forEach(function (a) { a.addEventListener('click', function () { m.open = false; }); });
  document.addEventListener('click', function (e) { if (m.open && !m.contains(e.target)) m.open = false; });
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape') m.open = false; });
});
