<#
.SYNOPSIS
    UAT fixture: prints each argument in brackets and exits 0.
#>
foreach ($argument in $args) {
    Write-Output "[$argument]"
}
exit 0
