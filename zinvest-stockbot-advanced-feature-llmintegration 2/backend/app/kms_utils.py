import os
from google.cloud import kms_v1
from Crypto.Cipher import AES
from Crypto.Random import get_random_bytes
import base64
import json

KMS_PROJECT = os.getenv("GCP_PROJECT")
KMS_LOCATION = os.getenv("KMS_LOCATION", "global")
KMS_KEY_RING = os.getenv("KMS_KEY_RING", "zinvest-keyring")
KMS_KEY_NAME = os.getenv("KMS_KEY_NAME", "zinvest-key")

_client = None
_key_name = None

def _init_kms():
    global _client, _key_name
    if _client is None:
        try:
            _client = kms_v1.KeyManagementServiceClient()
            _key_name = _client.crypto_key_path(KMS_PROJECT, KMS_LOCATION, KMS_KEY_RING, KMS_KEY_NAME)
        except Exception as e:
            print(f"KMS not available (local dev?): {e}")
            _client = None

def generate_dek_and_encrypt():
    _init_kms()
    if _client is None:
        raise Exception("KMS not configured")
    dek = get_random_bytes(32)
    resp = _client.encrypt(request={"name": _key_name, "plaintext": dek})
    encrypted_dek = resp.ciphertext
    return dek, encrypted_dek

def decrypt_dek(encrypted_dek: bytes) -> bytes:
    _init_kms()
    if _client is None:
        raise Exception("KMS not configured")
    resp = _client.decrypt(request={"name": _key_name, "ciphertext": encrypted_dek})
    return resp.plaintext

def encrypt_payload_with_dek(dek: bytes, payload: dict) -> bytes:
    iv = get_random_bytes(12)
    cipher = AES.new(dek, AES.MODE_GCM, nonce=iv)
    plaintext = json.dumps(payload).encode("utf-8")
    ciphertext, tag = cipher.encrypt_and_digest(plaintext)
    blob = iv + tag + ciphertext
    return base64.b64encode(blob)

def decrypt_payload_with_dek(dek: bytes, encrypted_blob: bytes) -> dict:
    raw = base64.b64decode(encrypted_blob)
    iv = raw[:12]; tag = raw[12:28]; ciphertext = raw[28:]
    cipher = AES.new(dek, AES.MODE_GCM, nonce=iv)
    plaintext = cipher.decrypt_and_verify(ciphertext, tag)
    return json.loads(plaintext)
