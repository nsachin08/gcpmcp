from __future__ import annotations

import base64
import json
import os
from typing import Any 

import httpx 
from google.auth.transport.requests import Request
from google.oauth2 import service_account
import google.auth 

SCOPES = ["https://www.googleapis.com/auth/cloud-platform"]

_credentials = None
_project_id: str | None = None

def _get_credentials():
    """ Resolve GCP credentials """
    global _credentials, _project_id
    if _credentials is not None:
        return _credentials 
    
    _project_id = os.getenv("GCP_PROJECT_ID")

    b64_key = os.getenv("GCP_SERVICE_ACCOUNT_KEY")
    if b64_key: 
        key_json = json.loads(base64.b64decode(b64_key))
        _credentials = service_account.Credentials.from_service_account_info(key_json, scopes=SCOPES)
        _project_id = _project_id or key_json.get("project_id")
        return _credentials
    
    raw_token = os.environ.get("GCP_ACCESS_TOKEN")
    if raw_token:
        from google.oauth2.credentials import Credentials as OAuth2Creds
        _credentials = OAuth2Creds(token=raw_token)
        return _credentials
    
    _credentials, default_project = google.auth.default(scopes=SCOPES)
    _project_id = _project_id or default_project 
    return _credentials

def get_project_id() -> str:
    _get_credentials()
    if not _project_id:
        raise ValueError("GCP project ID could not be determined from environment variables or credentials.")
    return _project_id

def _auth_headers() -> dict[str, str]:
    creds = _get_credentials()
    if not creds.valid:
        creds.refresh(Request())
    return {"Authorization": f"Bearer {creds.token}"}

async def gcp_get(url: str, params: dict[str, str] | None = None) -> dict[str,Any]:
    async with httpx.AsyncClient(timeout=30.00) as client:
        resp = await client.get(url, headers=_auth_headers(), params=params)
        resp.raise_for_status()
        return resp.json()

async def gcp_list_all(url: str , items_key: str, params: dict[str, str] | None = None) -> list[dict[str, Any]]:
    results:list[dict[str, Any]] = []
    next_page_token: str | None = None
    p = dict(params or {})

    while True:
        if next_page_token:
            p["pageToken"] = next_page_token
        data = await gcp_get(url, params=p)
        results.extend(data.get(items_key, []))
        next_page_token = data.get("nextPageToken")
        if not next_page_token:
            break
    return results

#-------------------------  Convenience functions for common GCP APIs -------------------------#

CONTAINER_BASE = "https://container.googleapis.com/v1/projects"


    
