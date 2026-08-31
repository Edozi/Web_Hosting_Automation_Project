<?php
$requested_host = htmlspecialchars($_SERVER['HTTP_HOST'] ?? 'Unknown Domain');
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">

    <title>Site Not Initialized</title>

    <script src="https://cdn.tailwindcss.com"></script>
</head>

<body class="bg-slate-950 text-slate-100 min-h-screen flex items-center justify-center font-sans">

    <main class="w-full max-w-2xl mx-auto px-6">

        <div class="rounded-2xl border border-slate-800 bg-slate-900 shadow-2xl overflow-hidden">

            <div class="p-8 sm:p-12 text-center">

                <div class="mx-auto mb-6 flex h-16 w-16 items-center justify-center rounded-2xl bg-amber-500/10 border border-amber-500/20">
                    <svg class="h-8 w-8 text-amber-400"
                         fill="none"
                         stroke="currentColor"
                         viewBox="0 0 24 24">
                        <path stroke-linecap="round"
                              stroke-linejoin="round"
                              stroke-width="2"
                              d="M12 9v2m0 4h.01M5.07 19h13.86c1.54 0 2.5-1.67 1.73-3L13.73 4c-.77-1.33-2.69-1.33-3.46 0L3.34 16c-.77 1.33.19 3 1.73 3z"/>
                    </svg>
                </div>

                <div class="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-emerald-500/10 border border-emerald-500/20 text-emerald-400 text-xs font-medium mb-6">
                    <span class="h-2 w-2 rounded-full bg-emerald-400"></span>
                    Server Online
                </div>

                <h1 class="text-3xl sm:text-4xl font-bold tracking-tight text-white mb-4">
                    Site Not Initialized
                </h1>

                <p class="text-slate-400 leading-relaxed mb-8">
                    The server is running successfully, but the requested domain
                    has not been initialized on this hosting environment.
                </p>

                <div class="rounded-xl bg-slate-950 border border-slate-800 p-4 text-left">

                    <p class="text-xs uppercase tracking-wider text-slate-500 mb-2">
                        Requested Domain
                    </p>

                    <p class="font-mono text-sm text-indigo-400 break-all">
                        <?php echo $requested_host; ?>
                    </p>

                </div>

            </div>

            <div class="border-t border-slate-800 px-6 py-4 text-center">
                <p class="text-xs text-slate-500">
                    Sanal Yazılım Web Hosting Environment
                </p>
            </div>

        </div>

    </main>

</body>
</html>