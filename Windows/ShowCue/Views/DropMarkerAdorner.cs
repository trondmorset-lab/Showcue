using System.Windows;
using System.Windows.Documents;
using System.Windows.Media;

namespace ShowCue.Views;

/// <summary>Strek langs over- eller underkanten av en rad som viser hvor cuene havner når de slippes.</summary>
public sealed class DropMarkerAdorner : Adorner
{
    private readonly bool _top;

    public DropMarkerAdorner(UIElement row, bool top) : base(row)
    {
        _top = top;
        IsHitTestVisible = false;
    }

    protected override void OnRender(DrawingContext dc)
    {
        var brush = Application.Current?.TryFindResource("Playhead") as Brush ?? Brushes.DodgerBlue;
        var size = AdornedElement.RenderSize;
        dc.DrawRectangle(brush, null, new Rect(0, _top ? 0 : size.Height - 2, size.Width, 2));
    }
}
