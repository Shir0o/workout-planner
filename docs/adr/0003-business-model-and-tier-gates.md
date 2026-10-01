# 0003: Commercial Architecture, Tier Gates, and Coach-Client Delegation Model

The product operates as "personal use first", with a zero-AI-inference-cost architecture (users bring their own AI via MCP). We define a 3-tier model: Free (offline logger + 1 plan), Pro ($4.99/mo or $29.99/yr for MCP connectivity), and Coach ($29.99/mo for up to 20 sponsored clients). 

To ensure identical client/coach experience in a single Flutter app, the domain model encapsulates Plan ownership and modification permissions: Coaches can assign plans to Clients, Clients can propose adjustments, and Coaches can accept or revert changes. If a client separates from a coach, they retain their plans plus a 7-day Pro grace period. In v1, the app runs the free/personal core without hard paywalls, but data models and MCP tokens carry tier and coach delegation metadata.
