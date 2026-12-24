namespace SnowCore;

public enum SnowState
{
    Waiting,
    Snowing,
    /// <summary>Started from the menu; ignores user activity.</summary>
    SnowingManually,
    /// <summary>No new flakes; the ones on screen are finishing their fall.</summary>
    Draining,
}

/// <summary>Decides when snow falls. Holds no clocks: callers pass in the time and idle seconds.</summary>
public sealed class SnowStateMachine
{
    private double drainUntil;
    private double lastIdle;

    public SnowState State { get; private set; } = SnowState.Waiting;
    public bool IsSnowing => State is SnowState.Snowing or SnowState.SnowingManually;

    /// <param name="enabled">False while automatic snow is paused; also ends automatic snow in progress.</param>
    /// <param name="blocked">Prevents automatic snow from starting, but does not end it.</param>
    /// <param name="drainSeconds">How long the slowest flake needs to leave the screen.</param>
    public void Update(double now, double idle, double threshold, bool enabled, bool blocked, double drainSeconds)
    {
        var shouldStart = enabled && !blocked && idle >= threshold;
        switch (State)
        {
            case SnowState.Waiting when shouldStart:
            case SnowState.Draining when shouldStart:
                State = SnowState.Snowing;
                break;
            // Idle time only ever goes down when there has been input.
            case SnowState.Snowing when !enabled || idle < lastIdle:
                Stop(now, drainSeconds);
                break;
            case SnowState.Draining when now >= drainUntil:
                State = SnowState.Waiting;
                break;
        }
        lastIdle = idle;
    }

    public void StartManually() => State = SnowState.SnowingManually;

    public void Stop(double now, double drainSeconds)
    {
        if (!IsSnowing) return;
        State = SnowState.Draining;
        drainUntil = now + drainSeconds;
    }

    /// <summary>Straight to waiting, for when nobody can see the screen.</summary>
    public void Reset() => State = SnowState.Waiting;
}
