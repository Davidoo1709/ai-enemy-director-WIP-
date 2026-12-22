namespace EnemyDirector.Host;

// One inference at a time. Urgent questions go first, but at most three of them pass a slow one that waits.
// A question is not asked when three recent inferences took longer than it has left and none was faster: its answer
// would come too late, and the questions behind it would wait for nothing. Fewer than three inferences say nothing,
// because the first one of a new prompt size can take seconds. An inference that was given up counts too. How long it
// would have taken is unknown, so it only tells of windows no longer than the time it had.
internal sealed class DecisionQueue(TimeProvider clock)
{
    sealed record Waiting(DecisionStages Question, TaskCompletionSource<bool> Turn);
    // Questions that are not asked give no new times, so a slow spell must not count for ever.
    static readonly TimeSpan Remembered = TimeSpan.FromSeconds(30);
    // A timer of Windows can end a window up to one step early.
    static readonly TimeSpan TimerStep = TimeSpan.FromMilliseconds(16);
    readonly object gate = new();
    readonly LinkedList<Waiting> urgents = new(), slows = new();
    readonly Queue<(long At, TimeSpan Took, bool Ended)> recent = new();
    bool busy;
    int burst;

    // True once the model is the question's, false when the question can no longer be answered in its window.
    // Only a question that got true is released.
    public async Task<bool> EnterAsync(bool urgent, DecisionStages question, CancellationToken token)
    {
        LinkedListNode<Waiting> waiting;
        lock (gate)
        {
            token.ThrowIfCancellationRequested();
            if (!busy)
            {
                if (TooLate(question)) return false;
                busy = true;
                return true;
            }
            waiting = (urgent ? urgents : slows).AddLast(new Waiting(question, new(TaskCreationOptions.RunContinuationsAsynchronously)));
        }
        using var registration = token.Register(() =>
        {
            lock (gate)
            {
                if (waiting.List is not { } lane) return;
                lane.Remove(waiting);
                waiting.Value.Turn.TrySetCanceled(token);
            }
        });
        return await waiting.Value.Turn.Task.ConfigureAwait(false);
    }

    // Gives the model on, with the time the inference of the finished question took or had.
    public void Release(DecisionStages finished)
    {
        lock (gate)
        {
            if (finished.Inference is { } took) recent.Enqueue((clock.GetTimestamp(), took, true));
            else if (finished.Unfinished is { } had) recent.Enqueue((clock.GetTimestamp(), had, false));
            while (true)
            {
                bool urgent = urgents.Count > 0 && (slows.Count == 0 || burst < 3);
                var lane = urgent ? urgents : slows;
                if (lane.First is not { } next) { busy = false; burst = 0; return; }
                lane.RemoveFirst();
                if (TooLate(next.Value.Question)) { next.Value.Turn.SetResult(false); continue; }
                burst = urgent && slows.Count > 0 ? burst + 1 : 0;
                next.Value.Turn.SetResult(true);
                return;
            }
        }
    }

    bool TooLate(DecisionStages question)
    {
        while (recent.TryPeek(out var oldest) && clock.GetElapsedTime(oldest.At) > Remembered) recent.Dequeue();
        var left = question.Left;
        question.Late = recent.Count(i => (i.Ended ? i.Took : i.Took + TimerStep) >= left) >= 3 &&
            !recent.Any(i => i.Ended && i.Took < left);
        return question.Late;
    }
}
