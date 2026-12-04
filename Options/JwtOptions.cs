using System.ComponentModel.DataAnnotations;

namespace GuMu.Api.Options;

public sealed class JwtOptions
{
    [Required]
    public string Issuer { get; set; } = "GuMu.Api";

    [Required]
    public string Audience { get; set; } = "GuMu.Unity";

    [Required, MinLength(32)]
    public string Key { get; set; } = string.Empty;

    [Range(5, 10080)]
    public int ExpirationMinutes { get; set; } = 720;
}
