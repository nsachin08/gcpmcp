from __future__ import annotations

import os
# from dotenv import load_dotenv
from mcp.server.fastmcp import FastMCP

# load_dotenv()

mcp = FastMCP(
    "gcp-infra",
    instructions=(
        "MCP Server for reading Google Cloud infratructure configurations. "
        "Provides tools for GKE"
    ),
)

import src.tools.gke as gke

for mod in [gke]:
    mod.register(mcp)

def main():
    """ Entry point- run with stdio or SSE transport.
    """
    transport = os.environ.get("MCP_TRANSPORT", "stdio") 

    if transport == "sse":
        host = os.environ.get("MCP_HOST", "0.0.0.0")
        port = int(os.environ.get("PORT" , os.environ.get("MCP_PORT", "8080")))
        mcp.run(transport="sse", host=host, port=port)
    else:
        mcp.run(transport="stdio")

if __name__ == "__main__":
    main()