"""Build the map page: one dot per company, grouped by city, and a timeline of the rounds.

Reads the JSON files of export/ and the latest department contours, and writes
site/index.html, a single file that needs no server. A group is a disc whose
area follows its number of companies; groups that would overlap push each other
apart, so Paris hides none of its neighbours.
Run after `make export`, with `make map`.
"""

import base64
import json
import math
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXPORT = ROOT / "export"
WEB = ROOT / "web"
OUT_FILE = ROOT / "site" / "index.html"

# Drawing units: the page scales the whole drawing to the screen.
WIDTH = 900
MARGIN = 10
# DOT_SPACING sets the area given to each company; DOT_RADIUS is smaller, to
# leave a gap between neighbours.
DOT_SPACING = 1.95
DOT_RADIUS = 1.5
GROUP_GAP = 0.7
# More buttons than this would push the list below the first screen.
SECTOR_BUTTONS = 8
# First year of the timeline: before it, the map has under 100 rounds a year.
FIRST_YEAR = 2010
MONTHS = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet",
          "août", "septembre", "octobre", "novembre", "décembre"]
# City labels placed by hand: side of the group, offsets, hidden on a phone.
LABELS = [
    ("Lyon", "start", 0, 0, False),
    ("Toulouse", "middle", 0, 29, False),
    ("Montpellier", "middle", 0, -19, True),
    ("Nantes", "start", 0, 0, False),
    ("Grenoble", "middle", 6, 34, False),
    ("Bordeaux", "start", 0, 0, False),
    ("Lille", "end", 0, 0, False),
    ("Marseille", "middle", -6, 26, True),
    ("Rennes", "start", 0, 0, True),
    ("Strasbourg", "end", 0, 0, True),
    ("Nice", "end", 0, -12, True),
]


def read_table(name: str) -> list[dict]:
    """Read one exported table as a list of rows."""
    table = json.loads((EXPORT / f"{name}.json").read_text(encoding="utf-8"))
    return [dict(zip(table["columns"], row)) for row in table["rows"]]


def latest_contours() -> list[dict]:
    """Read the department contours of the most recent dump."""
    path = max((ROOT / "data" / "raw").glob("*/department_contours.geojson"))
    return json.loads(path.read_text(encoding="utf-8"))["features"]


def lambert(longitude: float, latitude: float) -> tuple[float, float]:
    """Project a point like Lambert-93, the official projection of French maps.

    The sphere replaces the ellipsoid: the difference is invisible at this size.
    """
    south, north, origin = math.radians(44), math.radians(49), math.radians(46.5)

    def stretch(angle: float) -> float:
        return math.tan(math.pi / 4 + angle / 2)

    cone = math.log(math.cos(south) / math.cos(north)) / math.log(stretch(north) / stretch(south))
    factor = math.cos(south) * stretch(south) ** cone / cone
    distance = factor / stretch(math.radians(latitude)) ** cone
    angle = cone * math.radians(longitude - 3)
    # y grows downwards on a screen.
    return distance * math.sin(angle), distance * math.cos(angle) - factor / stretch(origin) ** cone


def draw_contours(features: list[dict]):
    """Return the SVG paths, the drawing height, and the function that places a point."""
    shapes = []
    for feature in features:
        polygons = feature["geometry"]["coordinates"]
        if feature["geometry"]["type"] == "Polygon":
            polygons = [polygons]
        shapes.append([[lambert(*point[:2]) for point in ring] for polygon in polygons for ring in polygon])
    points = [point for shape in shapes for ring in shape for point in ring]
    left, right = min(x for x, _ in points), max(x for x, _ in points)
    top, bottom = min(y for _, y in points), max(y for _, y in points)
    scale = (WIDTH - 2 * MARGIN) / (right - left)

    def place(x: float, y: float) -> tuple[float, float]:
        return round(MARGIN + (x - left) * scale, 1), round(MARGIN + (y - top) * scale, 1)

    paths = []
    for shape in shapes:
        path = ""
        for ring in shape:
            placed = [place(*point) for point in ring]
            # Rounding makes some neighbours identical: they add weight, not detail.
            kept = [p for i, p in enumerate(placed) if i == 0 or p != placed[i - 1]]
            if len(kept) > 3:
                path += "M" + "L".join(f"{x:g} {y:g}" for x, y in kept) + "Z"
        paths.append(path)
    return paths, round(2 * MARGIN + (bottom - top) * scale), place


def group_by_city(companies: list[dict], place) -> list[dict]:
    """Return one group per commune, the largest first, its highest amounts first."""
    by_commune = defaultdict(list)
    for company in companies:
        # The map promises a funding round for every dot.
        if company["latitude"] is not None and company["has_rounds"]:
            by_commune[company["commune_code"]].append(company)
    groups = []
    for members in by_commune.values():
        members.sort(key=lambda c: (-(c["disclosed_raised_eur"] or 0), c["company_name"].lower()))
        first = members[0]
        x, y = place(*lambert(first["longitude"], first["latitude"]))
        size = DOT_SPACING * math.sqrt(len(members)) if len(members) > 1 else 0
        groups.append({"name": first["commune_name"], "region": first["region_name"], "members": members,
                       "x": x, "y": y, "home": (x, y), "radius": size + DOT_RADIUS + GROUP_GAP})
    groups.sort(key=lambda g: (-len(g["members"]), g["name"]))
    return groups


def separate(groups: list[dict]) -> None:
    """Move overlapping groups apart, in place; the largest group never moves.

    Each round pulls every group a little towards its real position, then pushes
    overlapping pairs apart, the smaller one further. The last rounds only push.
    """
    pull_rounds, max_rounds, tolerance = 2500, 4000, 0.05
    for step in range(max_rounds):
        if step < pull_rounds:
            for group in groups[1:]:
                group["x"] += (group["home"][0] - group["x"]) * 0.02
                group["y"] += (group["home"][1] - group["y"]) * 0.02
        worst = 0.0
        for i, big in enumerate(groups):
            for small in groups[i + 1:]:
                dx, dy = small["x"] - big["x"], small["y"] - big["y"]
                needed = big["radius"] + small["radius"]
                if abs(dx) >= needed or abs(dy) >= needed:
                    continue
                distance = math.hypot(dx, dy)
                if distance >= needed:
                    continue
                if distance < 1e-6:  # same point: any direction will do
                    dx, dy, distance = 1.0, 1.0, math.sqrt(2)
                overlap = needed - distance
                worst = max(worst, overlap)
                n_big, n_small = len(big["members"]), len(small["members"])
                big_share = 0 if i == 0 else n_small / (n_big + n_small)
                big["x"] -= dx / distance * overlap * big_share
                big["y"] -= dy / distance * overlap * big_share
                small["x"] += dx / distance * overlap * (1 - big_share)
                small["y"] += dy / distance * overlap * (1 - big_share)
        if step >= pull_rounds and worst < tolerance:
            return
    raise RuntimeError(f"groups still overlap by {worst:.2f} after {max_rounds} rounds")


def rank_investors(on_map: set) -> tuple[list, dict, dict]:
    """Return [name, companies on the map], most active first, and the ranks per company and per round."""
    company_of = {r["round_id"]: r["company_id"] for r in read_table("rounds")}
    names = {i["investor_key"]: i["investor_name"] for i in read_table("investors")}
    funded, joined = defaultdict(set), defaultdict(set)
    for link in read_table("round_investors"):
        if company_of[link["round_id"]] in on_map:
            funded[link["investor_key"]].add(company_of[link["round_id"]])
            joined[link["investor_key"]].add(link["round_id"])
    order = sorted(funded, key=lambda key: (-len(funded[key]), names[key].lower()))
    ranks, round_ranks = defaultdict(list), defaultdict(list)
    for rank, key in enumerate(order):
        for company_id in funded[key]:
            ranks[company_id].append(rank)
        for round_id in joined[key]:
            round_ranks[round_id].append(rank)
    return [[names[key], len(funded[key])] for key in order], ranks, round_ranks


def rounds_by_company(round_ranks: dict) -> dict:
    """Return the rounds of each company: year, thousands of euros, is it debt, investor ranks."""
    rounds = defaultdict(list)
    for r in read_table("rounds"):
        amount = None if r["amount_eur"] is None else round(r["amount_eur"] / 1000)
        rounds[r["company_id"]].append(
            [int(r["round_date"][:4]), amount, int(r["stage"] == "Debt"), round_ranks[r["round_id"]]])
    return rounds


def label(groups: list[dict], name: str, side: str, dx: float, dy: float, minor: bool) -> dict:
    """Place a city name next to its group."""
    group = next(g for g in groups if g["name"] == name)
    direction = {"start": 1, "end": -1, "middle": 0}[side]
    return {"t": name, "a": side, "m": minor,
            "x": round(group["x"] + direction * (group["radius"] + 5) + dx, 1),
            "y": round(group["y"] + 5 + dy, 1)}


def as_text(number: int) -> str:
    return f"{number:,}".replace(",", "\u00a0")


def font(name: str) -> str:
    return base64.b64encode((WEB / "fonts" / name).read_bytes()).decode()


def main() -> int:
    companies = read_table("companies")
    meta = json.loads((EXPORT / "meta.json").read_text(encoding="utf-8"))
    paths, height, place = draw_contours(latest_contours())
    groups = group_by_city(companies, place)
    separate(groups)

    placed = [c for g in groups for c in g["members"]]
    paris = groups[0]
    share = len(paris["members"]) / len(placed)
    # The title of the page is written by hand: "Près de deux points sur trois sont à Paris".
    if paris["name"] != "Paris" or not 0.62 <= share <= 0.667:
        print(f"{paris['name']} holds {share:.1%} of the dots: rewrite the title in web/map_template.html.")
        return 1

    investors, ranks, round_ranks = rank_investors({c["company_id"] for c in placed})
    rounds = rounds_by_company(round_ranks)
    sectors = Counter(sector for c in placed for sector in c["company_sectors"] or [])
    paris_x, paris_y = round(paris["x"] - paris["radius"] - 24), 86
    data = {
        "w": WIDTH, "h": height, "c": DOT_SPACING, "r": DOT_RADIUS, "paths": paths,
        "labels": [label(groups, *args) for args in LABELS],
        "extra": f'<text class="big" text-anchor="end" x="{paris_x}" y="{paris_y}">Paris</text>'
                 f'<text class="sub" text-anchor="end" x="{paris_x}" y="{paris_y + 24}"></text>',
        "sectors": [sector for sector, _ in sectors.most_common(SECTOR_BUTTONS)],
        "regions": sorted({g["region"] for g in groups}),
        "investors": investors,
        # Company fields, in the order the page reads them: name, Tech.eu page,
        # sectors, amount, is the amount complete, year of last round, investors,
        # rounds.
        "places": [{"c": g["name"], "g": g["region"], "n": len(g["members"]),
                    "x": round(g["x"], 1), "y": round(g["y"], 1),
                    "f": [[c["company_name"], c["company_url"].split("/companies/")[1],
                           c["company_sectors"] or [], c["disclosed_raised_eur"],
                           c["is_raised_total_complete"], c["last_round_date"][:4],
                           ranks[c["company_id"]], rounds[c["company_id"]]]
                          for c in g["members"]]} for g in groups],
    }
    year, month, day = meta["funding_collected_at"][:10].split("-")
    data["years"] = list(range(FIRST_YEAR, int(year) + 1))
    early = sum(r[0] < FIRST_YEAR for c in placed for r in rounds[c["company_id"]])
    unknown = 1 - sum(bool(ranks[c["company_id"]]) for c in placed) / len(placed)
    page = (WEB / "map_template.html").read_text(encoding="utf-8")
    for key, value in {
        "__F400__": font("inter-400.woff2"),
        "__F600__": font("inter-600.woff2"),
        "__DATE__": f"{int(day)} {MONTHS[int(month) - 1]} {year}",
        "__LAST__": year,
        "__FIRST__": str(FIRST_YEAR),
        "__EARLY__": as_text(early),
        "__UNKNOWN__": str(round(100 * unknown)),
        "__PLACED__": as_text(len(placed)),
        "__UNPLACED__": as_text(len(companies) - len(placed)),
        # A company name holding "</script>" must not close the script.
        "__DATA__": json.dumps(data, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/"),
    }.items():
        page = page.replace(key, value)
    OUT_FILE.parent.mkdir(exist_ok=True)
    OUT_FILE.write_text(page, encoding="utf-8")
    print(f"{OUT_FILE.relative_to(ROOT)}: {len(placed)} companies, {len(groups)} cities, "
          f"{len(investors)} investors, {OUT_FILE.stat().st_size / 1e6:.2f} MB")
    return 0


if __name__ == "__main__":
    sys.exit(main())
