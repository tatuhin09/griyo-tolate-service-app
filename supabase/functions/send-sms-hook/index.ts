import { handleSmsRequest } from "./handler.ts";

Deno.serve((request) => handleSmsRequest(request));
