using ShowCue.Models;
using Cue = ShowCue.Models.Cue;

namespace ShowCue.Tests;

/// <summary>Dra og slipp i cuelista: ny rekkefølge og filnavn i lista. Samme tilfeller som på Mac.</summary>
public class ReorderTests
{
    private static List<Cue> L(params string[] numbers) => numbers.Select(n => (Cue)new MemoCue { Number = n }).ToList();
    private static string Order(IEnumerable<Cue>? cues) => cues == null ? "null" : string.Join(",", cues.Select(c => c.Number));
    private static Cue Get(List<Cue> l, string n) => l.First(c => c.Number == n);

    [Fact]
    public void MovingUpLandsAboveTheTarget()
    {
        var l = L("A", "B", "C", "D");
        Assert.Equal("A,D,B,C", Order(SceneLogic.Reorder(l, new[] { Get(l, "D") }, Get(l, "B"))));
    }

    [Fact]
    public void MovingDownLandsBelowTheTarget()
    {
        var l = L("A", "B", "C", "D");
        Assert.Equal("B,C,A,D", Order(SceneLogic.Reorder(l, new[] { Get(l, "A") }, Get(l, "C"))));
    }

    [Fact]
    public void SeveralCuesKeepTheirOrder()
    {
        var l = L("A", "B", "C", "D", "E");
        Assert.Equal("B,D,E,A,C", Order(SceneLogic.Reorder(l, new[] { Get(l, "C"), Get(l, "A") }, Get(l, "E"))));
        Assert.Equal("D,E,A,B,C", Order(SceneLogic.Reorder(l, new[] { Get(l, "E"), Get(l, "D") }, Get(l, "A"))));
    }

    [Fact]
    public void NothingChangesWhenTheTargetIsDragged()
    {
        var l = L("A", "B", "C");
        Assert.Null(SceneLogic.Reorder(l, new[] { Get(l, "A"), Get(l, "B") }, Get(l, "B")));
        Assert.Null(SceneLogic.Reorder(l, Array.Empty<Cue>(), Get(l, "B")));
        Assert.Null(SceneLogic.Reorder(l, new[] { Get(l, "A") }, new MemoCue { Number = "X" }));
    }

    [Fact]
    public void OnlyCuesInTheTargetsSceneMove()
    {
        var l = L("A1", "B1", "A2", "B2");
        l[0].Scene = "A"; l[1].Scene = "B"; l[2].Scene = "A"; l[3].Scene = "B";
        // Scenene ligger flettet i lista: bare A-cuene flyttes (A2 kommer over A1), B-cuene blir stående.
        Assert.Equal("A2,A1,B1,B2", Order(SceneLogic.Reorder(l, new[] { Get(l, "A2") }, Get(l, "A1"))));
        // A1 dras ned til A2: B1 står fortsatt mellom dem i lista, og A1 havner under A2.
        Assert.Equal("B1,A2,A1,B2", Order(SceneLogic.Reorder(l, new[] { Get(l, "A1") }, Get(l, "A2"))));
        // En cue fra en annen scene flyttes ikke.
        Assert.Null(SceneLogic.Reorder(l, new[] { Get(l, "B1") }, Get(l, "A2")));
    }

    [Fact]
    public void FileListShowsTheFirstNamesAndTheRest()
    {
        Assert.Equal("", Cue.FileList(new List<string>()));
        Assert.Equal("a.wav", Cue.FileList(new List<string> { "C:\\musikk\\a.wav" }));
        Assert.Equal("a.wav, b.wav", Cue.FileList(new List<string> { "/x/a.wav", "/x/b.wav" }));
        Assert.Equal("a.wav, b.wav +2", Cue.FileList(new List<string> { "/x/a.wav", "/x/b.wav", "/x/c.wav", "/x/d.wav" }));
        Assert.Equal("a.wav", Cue.FileList(new List<string> { "", "/x/a.wav", " " }));
    }

    [Fact]
    public void PlaylistAndSlideshowSummariesNameTheirFiles()
    {
        var p = new PlaylistCue { Files = new List<string> { "/x/a.wav", "/x/b.wav", "/x/c.wav" } };
        Assert.Contains("a.wav, b.wav +1", p.Summary);
        var s = new SlideshowCue { Files = new List<string> { "/x/1.png" } };
        Assert.Contains("1.png", s.Summary);
        Assert.DoesNotContain(":", new PlaylistCue().Summary);
    }
}
