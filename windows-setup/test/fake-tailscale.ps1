# Inputs are synthetic values in the calling test's scope.
switch ($args -join ' ') {
    'status --json --peers=false' { $fakeStatus | ConvertTo-Json -Compress }
    'serve status --json' { $fakeServe | ConvertTo-Json -Compress -Depth 8 }
    default { throw 'Unexpected command to fake Tailscale.' }
}
exit 0
