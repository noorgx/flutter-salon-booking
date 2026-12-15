"""Writes docs/diagrams/architecture.drawio (9 pages). Run: python scripts/generate_diagrams.py
Export: draw.io -x -f png -p <page, from 1> -o docs/diagrams/<n>.png docs/diagrams/architecture.drawio
"""

import pathlib
from xml.sax.saxutils import escape

OUT = pathlib.Path(__file__).resolve().parent.parent / "docs" / "diagrams" / "architecture.drawio"

# One color meaning on every page
OURS = "#1971C2"  # built in this repo
EXT = "#E8590C"  # outside systems and people's tools
DATA = "#2B8A3E"  # data stores, queues, caches
INFRA = "#495057"  # hosting, CI, network
RED = "#C92A2A"  # failure path
GREY = "#868E96"
FILL = {OURS: "#E7F5FF", EXT: "#FFF4E6", DATA: "#EBFBEE", INFRA: "#F1F3F5", RED: "#FFF5F5"}

# AWS architecture icon colors (official categories)
AWS_COMPUTE = "#ED7100"
AWS_DB = "#C925D1"
AWS_STORAGE = "#7AA116"
AWS_NET = "#8C4FFF"
AWS_SEC = "#DD344C"
AWS_MGMT = "#E7157B"
AWS_APP = "#E7157B"


class Page:
    def __init__(self, key, name, w=1500, h=900):
        self.key, self.name, self.w, self.h = key, name, w, h
        self.cells, self.n = [], 1

    def id(self):
        self.n += 1
        return f"{self.key}{self.n}"

    def add(self, style, value="", x=0, y=0, w=120, h=60, parent="1", edge=False, src=None, tgt=None, points=None):
        cid = self.id()
        a = f'id="{cid}" value="{escape(value, {chr(34): "&quot;"})}" style="{style}" parent="{parent}"'
        if edge:
            a += ' edge="1"' + (f' source="{src}"' if src else "") + (f' target="{tgt}"' if tgt else "")
            pts = ""
            if points:
                pts = '<Array as="points">' + "".join(f'<mxPoint x="{px}" y="{py}"/>' for px, py in points) + "</Array>"
            geo = f'<mxGeometry relative="1" as="geometry">{pts}</mxGeometry>'
        else:
            a += ' vertex="1"'
            geo = f'<mxGeometry x="{x}" y="{y}" width="{w}" height="{h}" as="geometry"/>'
        self.cells.append(f"<mxCell {a}>{geo}</mxCell>")
        return cid

    def title(self, text, sub=""):
        self.add("text;html=1;fontSize=20;fontStyle=1;align=left;verticalAlign=middle;", text, 40, 16, 1000, 32)
        if sub:
            self.add("text;html=1;fontSize=12;fontColor=#495057;align=left;verticalAlign=middle;", sub, 40, 46, 1300, 22)

    def box(self, label, x, y, w, h, color, bold=False, size=12):
        return self.add(
            f"rounded=1;arcSize=8;html=1;whiteSpace=wrap;fillColor={FILL.get(color, '#FFFFFF')};strokeColor={color};"
            f"strokeWidth=1.5;fontSize={size};{'fontStyle=1;' if bold else ''}",
            label, x, y, w, h,
        )

    def db(self, label, x, y, w=120, h=74, color=DATA):
        return self.add(
            f"shape=cylinder3;boundedLbl=1;backgroundOutline=1;size=10;html=1;whiteSpace=wrap;fillColor={FILL[color]};"
            f"strokeColor={color};strokeWidth=1.5;fontSize=11;",
            label, x, y, w, h,
        )

    def queue(self, label, x, y, w=150, h=48):
        return self.add(
            f"shape=mxgraph.basic.layered_rect;dx=8;html=1;whiteSpace=wrap;fillColor={FILL[DATA]};strokeColor={DATA};"
            "strokeWidth=1.5;fontSize=11;",
            label, x, y, w, h,
        )

    def redis(self, label, x, y, size=54):
        # Official Redis logo shape from the draw.io "mscae" / "cisco" set is not stable; use the AWS ElastiCache icon.
        return self.aws("elasticache_for_redis", label, x, y, AWS_DB, size)

    def group(self, label, x, y, w, h, color, dashed=True):
        return self.add(
            f"rounded=1;arcSize=3;html=1;fillColor=none;{'dashed=1;' if dashed else ''}strokeColor={color};strokeWidth=2;"
            f"verticalAlign=top;align=left;spacingLeft=10;spacingTop=4;fontStyle=1;fontColor={color};fontSize=12;",
            label, x, y, w, h,
        )

    def aws_group(self, kind, label, x, y, w, h, stroke, dashed=False):
        icons = {"cloud": "group_aws_cloud_alt", "region": "group_region", "vpc": "group_vpc2",
                 "public": "group_security_group", "private": "group_security_group", "az": None}
        icon = icons.get(kind)
        style = (
            f"points=[];outlineConnect=0;html=1;whiteSpace=wrap;fontSize=12;fontStyle=1;container=1;collapsible=0;"
            f"recursiveResize=0;shape=mxgraph.aws4.group;grIcon=mxgraph.aws4.{icon};strokeColor={stroke};fillColor=none;"
            f"verticalAlign=top;align=left;spacingLeft=30;fontColor={stroke};{'dashed=1;' if dashed else 'dashed=0;'}"
            if icon else
            f"rounded=0;html=1;fillColor=none;dashed=1;strokeColor={stroke};verticalAlign=top;align=center;fontColor={stroke};fontSize=12;fontStyle=1;"
        )
        return self.add(style, label, x, y, w, h)

    def aws(self, res, label, x, y, color, size=54):
        return self.add(
            f"sketch=0;outlineConnect=0;fontColor=#232F3E;gradientColor=none;fillColor={color};strokeColor=#ffffff;dashed=0;"
            f"verticalLabelPosition=bottom;verticalAlign=top;align=center;html=1;fontSize=11;fontStyle=0;aspect=fixed;"
            f"shape=mxgraph.aws4.resourceIcon;resIcon=mxgraph.aws4.{res};labelBackgroundColor=#FFFFFF;",
            label, x, y, size, size,
        )

    def person(self, label, x, y):
        return self.add(
            "shape=umlActor;verticalLabelPosition=bottom;verticalAlign=top;html=1;outlineConnect=0;fontSize=12;"
            "strokeColor=#343A40;fillColor=#FFFFFF;",
            label, x, y, 30, 56,
        )

    def arrow(self, s, t, label="", color=GREY, dashed=False, points=None, both=False):
        return self.add(
            f"edgeStyle=orthogonalEdgeStyle;rounded=1;html=1;endArrow=block;endFill=1;strokeColor={color};strokeWidth=1.5;"
            f"fontSize=10;labelBackgroundColor=#FFFFFF;{'dashed=1;' if dashed else ''}{'startArrow=block;startFill=1;' if both else ''}",
            label, edge=True, src=s, tgt=t, points=points,
        )

    def line(self, s, t, label=""):
        return self.add(f"endArrow=none;html=1;strokeColor={GREY};fontSize=10;labelBackgroundColor=#FFFFFF;", label, edge=True, src=s, tgt=t)

    def text(self, label, x, y, w=300, h=24, size=11, bold=False, color="#212529", align="left"):
        return self.add(
            f"text;html=1;whiteSpace=wrap;align={align};verticalAlign=middle;fontSize={size};fontColor={color};"
            f"{'fontStyle=1;' if bold else ''}",
            label, x, y, w, h,
        )

    def legend(self, x, y):
        self.text("Legend", x, y, 120, 20, 12, True)
        for i, (c, t) in enumerate([(OURS, "Built in this repo"), (EXT, "Outside system / user tool"),
                                    (DATA, "Data store / queue / cache"), (INFRA, "Hosting / CI / network"),
                                    (RED, "Failure path")]):
            self.add(f"rounded=1;html=1;fillColor={FILL[c]};strokeColor={c};strokeWidth=1.5;", "", x, y + 26 + i * 22, 16, 14)
            self.text(t, x + 24, y + 21 + i * 22, 190, 22, 11)

    def table(self, title, fields, x, y, color=DATA, w=240):
        h = 26 + 16 * len(fields)
        cid = self.add(
            f"swimlane;fontStyle=1;startSize=26;fillColor={FILL.get(color, '#fff')};strokeColor={color};html=1;fontSize=12;",
            title, x, y, w, h,
        )
        self.add("text;html=1;align=left;verticalAlign=top;spacingLeft=6;fontSize=10;whiteSpace=wrap;",
                 "<br>".join(fields), 0, 26, w, h - 26, parent=cid)
        return cid

    def az(self, path, label, x, y, size=50):
        return self.add(
            f"image;aspect=fixed;html=1;points=[];align=center;fontSize=11;image=img/lib/azure2/{path}.svg;"
            "verticalLabelPosition=bottom;verticalAlign=top;labelBackgroundColor=#FFFFFF;",
            label, x, y, size, size,
        )

    def phone(self, label, x, y, color=OURS):
        return self.add(
            f"shape=mxgraph.android.phone2;strokeWidth=2;html=1;fillColor={FILL[color]};strokeColor={color};"
            "verticalLabelPosition=bottom;verticalAlign=top;fontSize=11;whiteSpace=wrap;",
            label, x, y, 50, 90,
        )

    def state(self, label, x, y, color=OURS, w=150, h=50):
        return self.add(
            f"rounded=1;arcSize=30;html=1;whiteSpace=wrap;fillColor={FILL[color]};strokeColor={color};fontSize=11;",
            label, x, y, w, h,
        )

    def dot(self, x, y):
        return self.add("ellipse;html=1;fillColor=#212529;strokeColor=none;", "", x, y, 20, 20)

    def xml(self):
        edges = [c for c in self.cells if 'edge="1"' in c]
        others = [c for c in self.cells if 'edge="1"' not in c]
        body = '<mxCell id="0"/><mxCell id="1" parent="0"/>' + "".join(edges + others)
        return (
            f'<diagram id="{self.key}" name="{escape(self.name)}"><mxGraphModel dx="{self.w}" dy="{self.h}" grid="1" gridSize="10" '
            f'guides="1" tooltips="1" connect="1" arrows="1" fold="1" page="1" pageScale="1" pageWidth="{self.w}" '
            f'pageHeight="{self.h}" math="0" shadow="0"><root>{body}</root></mxGraphModel></diagram>'
        )


pages = []


def msg(p, xs, a, b, label, y, color="#212529"):
    p.add(f"endArrow=block;endFill=1;html=1;strokeColor={color};fontSize=10;labelBackgroundColor=#FFFFFF;fontColor={color};", label, edge=True)
    p.cells[-1] = p.cells[-1].replace('<mxGeometry relative="1" as="geometry"></mxGeometry>',
        f'<mxGeometry relative="1" as="geometry"><mxPoint x="{xs[a]}" y="{y}" as="sourcePoint"/><mxPoint x="{xs[b]}" y="{y}" as="targetPoint"/></mxGeometry>')


def lifelines(p, cols, top=90, gap=270, x0=60, height=780):
    xs = []
    for i, (n, c) in enumerate(cols):
        x = x0 + i * gap
        xs.append(x + 90)
        p.box(f"<b>{n}</b>", x, top, 180, 40, c)
        p.add(f"line;strokeWidth=1;direction=south;html=1;dashed=1;strokeColor={GREY};", "", x + 89, top + 40, 2, height)
    return xs


# ---------- 1. Context ----------
p = Page("ctx", "1 System context", 1400, 700)
p.title("System context (C4 level 1)", "Salon and clinic booking: Flutter app on iOS and Android, own Supabase back end")
cust = p.person("Customer (phone)", 60, 200)
staff = p.person("Salon owner / stylist", 60, 450)
app = p.box("<b>Salon booking</b><br>Flutter app (offline-first)<br>+ Supabase back end<br>(Postgres, Auth, Edge Functions)", 330, 270, 300, 110, OURS)
stripe = p.box("<b>Stripe</b><br>PaymentSheet: card, Apple Pay, Google Pay", 760, 130, 280, 60, EXT)
fcm = p.box("<b>Firebase Cloud Messaging</b><br>push reminders (APNs on iOS)", 760, 280, 280, 60, EXT)
stores = p.box("<b>App Store / Google Play</b><br>via Codemagic", 760, 430, 280, 60, EXT)
gh = p.box("<b>GitHub Actions</b><br>analyze, tests, APK, pgTAP, functions", 330, 100, 300, 60, INFRA)
p.arrow(cust, app, "book, pay, get reminded")
p.arrow(staff, app, "appointments (RLS)")
p.arrow(app, stripe, "PaymentIntent")
p.arrow(stripe, app, "webhook (signed)", dashed=True, points=[(900, 230), (480, 230)])
p.arrow(app, fcm, "push")
p.arrow(stores, app, "release builds", dashed=True)
p.arrow(gh, app, "tests", dashed=True)
p.legend(1110, 420)
pages.append(p)

# ---------- 2. Containers ----------
p = Page("cnt", "2 Containers", 1650, 900)
p.title("Containers (C4 level 2)", "Inside the phone: Riverpod state, drift cache and outbox. Server: Supabase.")
p.group("Flutter app (iOS, Android)", 40, 90, 420, 760, OURS)
ui = p.box("<b>UI</b> Material 3, go_router<br>Salons, Book, My appointments", 70, 130, 360, 60, OURS)
rp = p.box("<b>Riverpod providers</b><br>cache-then-network, online state", 70, 230, 360, 60, OURS)
ob = p.box("<b>OutboxProcessor</b><br>ordered, idempotent (client_ref), backoff", 70, 330, 360, 60, OURS)
dr = p.db("drift (SQLite)<br>catalogue cache, my appointments,<br>outbox", 140, 430, 220, 110)
pay = p.box("<b>Payments</b> flutter_stripe<br>PaymentSheet", 70, 590, 170, 60, OURS)
push = p.box("<b>Push</b> firebase_messaging<br>+ local notifications", 260, 590, 170, 60, OURS)
api = p.box("<b>SalonApi</b> supabase_flutter<br>PostgREST, RPC, functions", 70, 700, 360, 60, OURS)
p.group("Supabase", 540, 90, 760, 760, INFRA)
kong = p.box("API gateway (Kong)", 580, 130, 240, 50, INFRA)
auth = p.box("<b>Auth</b> (GoTrue)<br>JWT", 580, 230, 200, 60, INFRA)
rest = p.box("<b>PostgREST</b><br>tables, RPC (book, cancel, slots)", 820, 230, 260, 60, INFRA)
edge = p.box("<b>Edge Functions</b> (Deno)<br>payment-sheet, stripe-webhook,<br>send-reminders", 580, 360, 300, 80, OURS)
pg = p.db("Postgres 17<br>exclusion constraint, RLS,<br>pg_cron, pg_net, Vault", 860, 520, 260, 140)
sm = p.box("<b>Stripe API</b><br>(stripe-mock in CI)", 1360, 360, 240, 60, EXT)
fcm = p.box("<b>FCM HTTP v1</b>", 1360, 500, 240, 50, EXT)
for a, b in [(ui, rp), (rp, ob), (ob, dr), (rp, dr)]:
    p.arrow(a, b, "")
p.arrow(ob, api, "", points=[(40 + 410, 360), (450, 730)])
p.arrow(api, kong, "HTTPS + JWT", points=[(500, 730), (500, 155)])
p.arrow(pay, edge, "", dashed=True, points=[(155, 680), (520, 680), (520, 400)])
p.arrow(kong, auth, "")
p.arrow(kong, rest, "")
p.arrow(kong, edge, "", points=[(560, 155), (560, 400)])
p.arrow(rest, pg, "", points=[(1050, 290), (1050, 520)])
p.text("SQL as the user (RLS)", 1060, 460, 170, 20, 10)
p.arrow(edge, pg, "service role", points=[(730, 590)])
p.arrow(pg, edge, "pg_net every 10 min", dashed=True, points=[(990, 480), (850, 480)])
p.arrow(edge, sm, "")
p.arrow(edge, fcm, "", dashed=True, points=[(880, 430), (1330, 430), (1330, 525)])
p.arrow(fcm, push, "notification", dashed=True, points=[(1480, 800), (345, 800)])
p.legend(1360, 620)
pages.append(p)

# ---------- 3. Deployment ----------
p = Page("dep", "3 Deployment", 1500, 760)
p.title("Deployment: stores via Codemagic, hosted Supabase; CI on local Supabase")
p.group("Production (not applied here: needs the user's accounts)", 40, 90, 680, 520, DATA)
for i, t in enumerate(["Codemagic android-release: appbundle -> Play internal track", "Codemagic ios-release (mac mini M2): ipa -> TestFlight",
                       "Supabase project: supabase db push; functions deploy", "Function secrets: STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET, FCM_SERVICE_ACCOUNT",
                       "Vault: functions_url, service_role_key (pg_cron -> pg_net)", "Stripe: Apple Pay merchant id, Google Pay enabled, webhook endpoint",
                       "Firebase project: google-services.json, GoogleService-Info.plist, APNs key"]):
    p.box(t, 70, 130 + i * 66, 620, 48, EXT if i in (3, 5, 6) else INFRA)
p.group("GitHub Actions (2 jobs in parallel)", 780, 90, 680, 640, INFRA)
app_steps = ["app: flutter 3.50.3, pub get, build_runner", "analyze (0 issues)", "unit + widget tests", "debug APK (artifact)"]
be_steps = ["backend: supabase start + stripe-mock", "db reset; pgTAP 14", "Edge Function tests 5", "pg_cron -> pg_net reminder call", "app API layer vs local back end 4"]
prev = None
for i, s_ in enumerate(app_steps):
    b = p.box(s_, 800, 130 + i * 70, 300, 48, INFRA)
    if prev: p.arrow(prev, b, "")
    prev = b
prev = None
for i, s_ in enumerate(be_steps):
    b = p.box(s_, 1130, 130 + i * 70, 310, 48, INFRA)
    if prev: p.arrow(prev, b, "")
    prev = b
pages.append(p)

# ---------- 4. Data flow ----------
p = Page("df", "4 Data flow", 1650, 680)
p.title("Data flow: an offline booking from tap to reminder")
tap = p.box("tap a time<br>BookingRequest + client_ref (uuid)", 40, 140, 220, 70, OURS)
q = p.db("outbox (drift)<br>state = pending", 310, 130, 170, 90)
net = p.box("online again<br>(connectivity_plus)", 310, 300, 170, 60, INFRA)
rpc = p.box("<b>book_appointment</b> RPC<br>same client_ref -> same row", 540, 140, 230, 70, OURS)
ex = p.box("23P01 taken / 23514 hours<br>-> outbox failed + reason", 540, 300, 230, 60, RED)
hold = p.db("appointment<br>awaiting_payment<br>hold 10 min", 830, 120, 170, 110)
ps = p.box("payment-sheet fn<br>PaymentIntent (idempotency key)", 1060, 140, 230, 70, OURS)
wh = p.box("stripe-webhook<br>event id once", 1350, 140, 200, 70, OURS)
bk = p.db("booked", 1380, 290, 140, 80)
cron = p.box("pg_cron: release holds (1 min)<br>reminders (10 min)", 830, 330, 250, 60, INFRA)
rem = p.box("send-reminders: claim row,<br>FCM v1 to device tokens", 1100, 460, 260, 60, OURS)
sync = p.box("app: incremental sync<br>(updated_at > newest stored)", 540, 460, 260, 60, OURS)
for a, b, l in [(tap, q, "saved first"), (q, rpc, "flush"), (rpc, hold, ""), (hold, ps, "Pay"), (ps, wh, "Stripe event"), (wh, bk, "")]:
    p.arrow(a, b, l)
p.arrow(net, q, "", dashed=True)
p.arrow(rpc, ex, "rejected", color=RED)
p.arrow(hold, cron, "expired -> cancelled", dashed=True)
p.arrow(bk, rem, "", points=[(1450, 490)])
p.arrow(cron, rem, "")
p.arrow(bk, sync, "", dashed=True, points=[(1450, 600), (670, 600)])
p.legend(60, 450)
pages.append(p)

# ---------- 5. Sequence ----------
p = Page("seq", "5 Sequence", 1700, 980)
p.title("Sequence: book offline, sync, pay", "Normal path in black, failure paths in red")
xs = lifelines(p, [("Flutter app", OURS), ("drift outbox", DATA), ("PostgREST / RPC", INFRA), ("Postgres", DATA), ("Edge Functions", OURS), ("Stripe", EXT)], height=820)
msg(p, xs, 0, 1, "enqueue(BookingRequest, client_ref)", 160)
msg(p, xs, 1, 0, "Waiting to send (offline banner)", 195)
msg(p, xs, 0, 2, "online: rpc book_appointment(client_ref, ...)", 245)
msg(p, xs, 2, 3, "insert as user: trigger + exclusion constraint", 285)
msg(p, xs, 3, 2, "awaiting_payment, amount_due, hold 10 min", 325)
msg(p, xs, 0, 1, "markSent(appointment)", 360)
msg(p, xs, 0, 4, "payment-sheet {appointment_id}", 405)
msg(p, xs, 4, 5, "customer, PaymentIntent, ephemeral key", 445)
msg(p, xs, 4, 0, "client secret -> PaymentSheet (card, Apple Pay, Google Pay)", 485)
msg(p, xs, 5, 4, "payment_intent.succeeded (signed)", 530)
msg(p, xs, 4, 3, "payment once by event id; status booked", 570)
p.add(f"rounded=1;arcSize=4;html=1;whiteSpace=wrap;fillColor=none;strokeColor={RED};strokeWidth=1.5;fontSize=12;align=left;verticalAlign=top;spacingLeft=12;spacingTop=6;",
      "<b>alt: failure paths</b>", 40, 600, 1640, 360)
msg(p, xs, 2, 0, "connection drops after the insert: no answer", 645, RED)
msg(p, xs, 0, 2, "retry with the same client_ref -> existing row, no duplicate", 685, RED)
msg(p, xs, 3, 2, "23P01: slot taken while the phone was offline", 735, RED)
msg(p, xs, 0, 1, "markFailed('That time was taken while you were offline.')", 775, RED)
msg(p, xs, 5, 4, "same event again -> no change", 825, RED)
msg(p, xs, 5, 4, "paid after hold expired -> refund", 875, RED)
msg(p, xs, 5, 4, "forged signature -> 400", 920, RED)
pages.append(p)

# ---------- 6. Use cases ----------
p = Page("uc", "6 Use cases", 1400, 720)
p.title("Use cases")
cu = p.person("Customer", 80, 240)
st = p.person("Stylist", 1250, 200)
ow = p.person("Owner", 1250, 470)
p.group("Salon booking app", 260, 90, 900, 590, OURS)
items = [("Browse salons and services (offline too)", 290, 120), ("Book a time (queued when offline)", 290, 200), ("Pay: card, Apple Pay, Google Pay", 290, 280),
         ("Pay a 20% deposit for long services", 290, 360), ("Get push reminders (day before, 2 h)", 290, 440), ("Cancel 12 h ahead", 290, 520),
         ("See my appointments", 740, 140), ("Mark done / no-show", 740, 220), ("Set services, prices, deposit", 740, 420), ("See payments", 740, 500)]
els = [p.add(f"ellipse;html=1;whiteSpace=wrap;fillColor={FILL[OURS]};strokeColor={OURS};fontSize=11;", t, x, y, 380, 56) for t, x, y in items]
for i in range(6):
    p.line(cu, els[i])
for i in (6, 7):
    p.line(st, els[i])
for i in (6, 7, 8, 9):
    p.line(ow, els[i])
pages.append(p)

# ---------- 7. Modules ----------
p = Page("mod", "7 Modules", 1500, 780)
p.title("Modules")
a1 = p.table("app/lib/ui/screens.dart", ["SalonsScreen, BookScreen,", "AppointmentsScreen, OfflineBanner"], 60, 110, OURS, 320)
a2 = p.table("app/lib/state/providers.dart", ["salons/services/stylists (cache-then-network)", "myAppointments (incremental sync)", "online, outboxSync (backoff)"], 60, 260, OURS, 320)
a3 = p.table("app/lib/sync/outbox.dart", ["OutboxProcessor, OutboxStore,", "BookingApi (interfaces)"], 60, 440, OURS, 320)
a4 = p.table("app/lib/data", ["local_db.dart (drift, implements OutboxStore)", "api.dart (SalonApi implements BookingApi)", "models.dart"], 60, 590, OURS, 320)
a5 = p.table("app/lib/payments.dart, push.dart", ["PaymentSheet", "FCM register, foreground, tap -> route"], 450, 110, OURS, 320)
f1 = p.table("supabase/functions", ["payment-sheet, stripe-webhook,", "send-reminders (+ fcm.ts), _shared"], 450, 300, OURS, 320)
m1 = p.table("supabase/migrations", ["0001 salon core (constraint, trigger, slots)", "0002 rls + book/cancel RPCs", "0003 reminders (pg_cron, pg_net)", "0004 stripe_customers"], 450, 470, DATA, 320)
t = p.table("tests", ["app/test: outbox (7), widgets (3)", "app/test/backend: API layer (4)", "supabase/tests: pgTAP (14)", "tests/functions.test.mjs (5)"], 860, 110, INFRA, 330)
p.arrow(a1, a2, ""); p.arrow(a2, a3, ""); p.arrow(a3, a4, "interfaces", dashed=True)
p.arrow(a4, m1, "RPC / REST", points=[(420, 640), (420, 560)])
pages.append(p)

# ---------- 8. ERD ----------
p = Page("erd", "8 ERD", 1650, 800)
p.title("Database (server) and local cache (phone)")
sal = p.table("salons", ["<b>id</b>", "name, city, timezone"], 60, 110, DATA, 240)
mem = p.table("salon_members", ["<b>salon_id, user_id</b>", "role (owner|stylist)"], 60, 260, DATA, 240)
sty = p.table("stylists", ["<b>id</b>", "<i>salon_id</i>, user_id, name, active"], 360, 110, DATA, 270)
svc = p.table("services", ["<b>id</b>", "<i>salon_id</i>, minutes", "price_cents, currency, deposit_only"], 360, 260, DATA, 270)
ss = p.table("stylist_services", ["<b>stylist_id, service_id</b>"], 360, 430, DATA, 270)
sh = p.table("shifts", ["<b>stylist_id, weekday, starts</b>", "ends"], 360, 530, DATA, 270)
ap = p.table("appointments", ["<b>id</b>", "customer_id, <b>client_ref</b> (unique per customer)", "salon, service, stylist", "starts_at, <b>slot tstzrange</b>",
                              "status, amount_due_cents, hold_until", "payment_intent_id (unique)", "EXCLUDE (stylist_id =, slot &&)"], 700, 110, OURS, 340)
pay = p.table("payments", ["<b>id</b>", "<i>appointment_id</i>", "<b>stripe_event_id</b> (unique)", "amount_cents, status"], 1100, 110, OURS, 260)
rem = p.table("reminders", ["<b>appointment_id, kind</b>", "sent_at"], 1100, 300, OURS, 260)
dev = p.table("device_tokens", ["<b>token</b>", "user_id, platform"], 1100, 430, DATA, 260)
sc = p.table("stripe_customers", ["<b>user_id</b>", "customer_id (unique)"], 1100, 560, DATA, 260)
loc = p.table("phone: drift", ["cached_rows (kind, json, fetched_at)", "my_appointments (id, json, updated_at)", "outbox (client_ref, ..., state, attempts)"], 1400, 110, OURS, 230)
rel = f"edgeStyle=entityRelationEdgeStyle;html=1;endArrow=ERmandOne;startArrow=ERzeroToMany;strokeColor={GREY};"
for a, b in [(mem, sal), (sty, sal), (svc, sal), (ss, sty), (ss, svc), (sh, sty), (ap, sty), (ap, svc), (pay, ap), (rem, ap)]:
    p.add(rel, edge=True, src=a, tgt=b)
p.arrow(loc, ap, "client_ref", dashed=True, points=[(1515, 80), (870, 80)])
pages.append(p)

# ---------- 9. States ----------
p = Page("st", "9 State machine", 1550, 640)
p.title("State machines: outbox item (phone) and appointment (server)")
d1 = p.dot(40, 135)
pen = p.state("pending<br>(queued on phone)", 100, 120, EXT, 170)
sent = p.state("sent", 400, 60, DATA)
fail = p.state("failed<br>(reason shown)", 400, 180, RED)
p.arrow(d1, pen, "tap")
p.arrow(pen, sent, "server answered", points=[(185, 85)])
p.arrow(pen, fail, "23P01 / 23514 / 8 tries", points=[(185, 205)])
p.text("network error: stays pending, retried with backoff 2 s to 5 min", 40, 238, 420, 22, 11)
d2 = p.dot(40, 395)
aw = p.state("awaiting_payment<br>(hold 10 min)", 180, 380, EXT, 170)
bk = p.state("booked", 400, 300, DATA)
ca = p.state("cancelled", 400, 470, RED)
dn = p.state("done", 700, 250, DATA)
ns = p.state("no_show", 700, 360, INFRA)
p.arrow(d2, aw, "paid")
p.arrow(d2, bk, "free service", points=[(50, 270), (475, 270)])
p.arrow(aw, bk, "webhook: paid", points=[(265, 325)])
p.arrow(aw, ca, "hold expired / cancel", points=[(265, 495)])
p.arrow(bk, ca, "cancel (customer >12 h, salon any time)")
p.arrow(bk, dn, "salon"); p.arrow(bk, ns, "salon")
p.text("Only awaiting_payment and booked occupy the calendar (exclusion constraint WHERE clause).", 100, 570, 900, 22, 11)
p.legend(1200, 300)
pages.append(p)

OUT.parent.mkdir(parents=True, exist_ok=True)
OUT.write_text('<mxfile host="generate_diagrams.py">' + "".join(pg.xml() for pg in pages) + "</mxfile>\n", encoding="utf-8")
print(f"wrote {OUT} ({len(pages)} pages)")
