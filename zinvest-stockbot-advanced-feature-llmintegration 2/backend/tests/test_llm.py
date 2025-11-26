import pytest
from ..app.llm_orchestrator import LocalIntentClassifier, LLMContext

def test_intent_classifier_chart():
    intent, args = LocalIntentClassifier.classify("show RELIANCE chart")
    assert intent == "chart"

def test_intent_classifier_price():
    intent, args = LocalIntentClassifier.classify("price TCS")
    assert intent == "price"

def test_intent_classifier_compare():
    intent, args = LocalIntentClassifier.classify("compare INFY WIPRO")
    assert intent == "compare"

def test_intent_classifier_order():
    intent, args = LocalIntentClassifier.classify("buy 10 RELIANCE")
    assert intent == "order"
    assert args.get("side") == "buy"
    assert args.get("quantity") == 10

def test_intent_classifier_unknown():
    intent, args = LocalIntentClassifier.classify("hello world")
    assert intent == "unknown"
