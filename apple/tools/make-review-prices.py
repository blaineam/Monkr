#!/usr/bin/env python3
"""Writes .suite-inputs/MonkrReviewPlans.storekit: the test plans at the prices the App Store shows, for the App Review pictures.

This repo holds no prices, so they are typed here and the file is git-ignored. Every product must be given:

  apple/tools/make-review-prices.py pro.monthly=0.00 pro.yearly=0.00 lifetime=0.00 suite.suite.monthly=0.00 suite.suite.yearly=0.00 \\
    suite.ultimate.monthly=0.00 suite.ultimate.yearly=0.00 suite.ultimate.lifetime=0.00

PlansUITests.testReviewPictureOfEveryPurchase reads it from here.
"""
import json, os, re, sys

here = os.path.dirname(os.path.abspath(__file__))
prefix = "com.blainemiller.Monkr."
plans = json.load(open(os.path.join(here, "../SuiteTests/MonkrTestPlans.storekit"), encoding="utf-8"))
items = plans["products"] + [s for g in plans["subscriptionGroups"] for s in g["subscriptions"]]
prices = dict(a.split("=", 1) for a in sys.argv[1:] if "=" in a)
wanted = {i["productID"].removeprefix(prefix) for i in items}
if set(prices) != wanted or not all(re.fullmatch(r"\d+\.\d\d", p) and float(p) > 0 for p in prices.values()):
    sys.exit(f"give each of these a price like 1.23: {' '.join(sorted(wanted))}")
for i in items:
    i["displayPrice"] = prices[i["productID"].removeprefix(prefix)]
out = os.path.join(here, "../.suite-inputs/MonkrReviewPlans.storekit")
os.makedirs(os.path.dirname(out), exist_ok=True)
json.dump(plans, open(out, "w", encoding="utf-8"), indent=2)
print(os.path.normpath(out))
