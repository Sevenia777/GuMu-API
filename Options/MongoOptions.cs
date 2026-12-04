using System.ComponentModel.DataAnnotations;

namespace GuMu.Api.Options;

public sealed class MongoOptions
{
    [Required]
    public string ConnectionString { get; set; } = string.Empty;

    [Required]
    public string DatabaseName { get; set; } = "GuMu";

    [Required]
    public string UsersCollectionName { get; set; } = "users";
}
