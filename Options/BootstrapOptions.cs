namespace GuMu.Api.Options;

public sealed class BootstrapOptions
{
    public string AdminUsername { get; set; } = string.Empty;
    public string AdminPassword { get; set; } = string.Empty;
    public string VipUsername { get; set; } = string.Empty;
    public string VipPassword { get; set; } = string.Empty;
}
