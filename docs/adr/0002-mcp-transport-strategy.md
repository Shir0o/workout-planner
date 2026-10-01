# 0002: Embedded Local HTTP/SSE MCP Server vs Remote Sync Relay

To let external AI assistants (Claude Desktop, Gemini, ChatGPT) interact with the workout planner, we need an MCP transport. Since the Flutter app operates offline-first on the user's mobile device, we support a dual model: an embedded local lightweight HTTP/SSE server in the app when running on local networks/desktops, paired with an optional secure cloud sync relay API (`mcp.workoutplanner.app/u/:userId`) where the app syncs its JSON state and the relay serves external MCP clients over HTTPS with scoped bearer tokens.
