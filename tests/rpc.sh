#!/bin/sh
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Drake Stapleton
# A conversation over the text protocol, answered by a simulated service.
# Started by tests/run.sh, inside a private empty folder.
set -eu
printf '%s\n' '{"type":"prompt","message":"first"}' '{"type":"get_messages"}' '{"type":"prompt","message":"second"}' '{"type":"get_state"}' '{"type":"get_session_stats"}' '{"type":"get_messages"}' | SYM_HOME=$PWD/home "$BUILD/test/rpc" rpc > responses
jq -es 'length==6 and .[0].data.messageCount==2 and (.[1].data.messages|length)==2 and .[2].data.messageCount==4 and .[3].data.messageCount==4 and .[4].data.totalMessages==4 and (.[5].data.messages|length)==4 and .[5].data.messages[2].content=="second"' responses
