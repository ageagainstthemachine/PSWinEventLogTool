@{
    Severity     = @('Error', 'Warning')
    ExcludeRules = @(
        # This is an interactive console tool, so writing to the host is intended
        'PSAvoidUsingWriteHost'
    )
    Rules        = @{
        PSUseCompatibleSyntax = @{
            Enable         = $true
            TargetVersions = @('3.0', '4.0', '5.1', '7.0')
        }
    }
}
