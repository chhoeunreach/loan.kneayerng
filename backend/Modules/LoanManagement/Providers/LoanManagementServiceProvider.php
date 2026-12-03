<?php

namespace Modules\LoanManagement\Providers;

use Illuminate\Console\Scheduling\Schedule;
use Illuminate\Support\ServiceProvider;
use Modules\LoanManagement\Console\Commands\FlushLoanFeedViews;

class LoanManagementServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        //
    }

    public function boot(): void
    {
        $this->registerFeedConnection();
        $this->app->register(RouteServiceProvider::class);
        $this->loadMigrationsFrom(__DIR__ . '/../Database/Migrations');
        $this->registerConsoleCommands();
    }

    /**
     * Registers the feed maintenance command and schedules it to flush
     * Redis-buffered view counters into `mysql_feed` every minute.
     */
    protected function registerConsoleCommands(): void
    {
        if (!$this->app->runningInConsole()) {
            return;
        }

        $this->commands([FlushLoanFeedViews::class]);

        $this->app->booted(function () {
            try {
                $schedule = $this->app->make(Schedule::class);
                $schedule->command('loan-feed:flush-views')
                    ->everyMinute()
                    ->withoutOverlapping();
            } catch (\Throwable $e) {
                // Scheduler unavailable in this host context; the command
                // can still be run manually via `php artisan loan-feed:flush-views`.
            }
        });
    }

    /**
     * Registers dedicated `mysql_feed` connection when not explicitly defined
     * in config/database.php, allowing zero-downtime split to a separate DB server.
     */
    protected function registerFeedConnection(): void
    {
        if (config('database.connections.mysql_feed')) {
            return;
        }

        $base = config('database.connections.mysql_loan')
            ?? config('database.connections.mysql')
            ?? [];

        if (empty($base)) {
            return;
        }

        config([
            'database.connections.mysql_feed' => array_merge($base, [
                'host' => env('DB_FEED_HOST') ?: ($base['host'] ?? '127.0.0.1'),
                'port' => env('DB_FEED_PORT') ?: ($base['port'] ?? '3306'),
                'database' => env('DB_FEED_DATABASE') ?: 'social',
                'username' => env('DB_FEED_USERNAME') ?: ($base['username'] ?? 'root'),
                'password' => env('DB_FEED_PASSWORD') ?: ($base['password'] ?? ''),
                'unix_socket' => env('DB_FEED_SOCKET') ?: ($base['unix_socket'] ?? ''),
            ]),
        ]);
    }
}
