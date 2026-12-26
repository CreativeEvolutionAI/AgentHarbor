namespace AgentHarbor;

static class Program
{
    [STAThread]
    static int Main(string[] args)
    {
        ApplicationConfiguration.Initialize();
        bool smoke = args.Contains("--smoke-test");
        try
        {
            using var window = new Dashboard(smoke ? new Preferences() : Preferences.Read());
            if (smoke) window.Shown += (_, _) => window.BeginInvoke(new Action(window.Smoke));
            Application.Run(window);
            return smoke && !window.SmokePassed ? 2 : 0;
        }
        catch (Exception ex)
        {
            if (!smoke) MessageBox.Show(ex.Message, "AgentHarbor", MessageBoxButtons.OK, MessageBoxIcon.Error);
            return 1;
        }
    }
}
