<?php

namespace Modules\LoanManagement\Providers;

use Illuminate\Support\ServiceProvider;
use Modules\LoanManagement\Providers\RouteServiceProvider;

class LoanManagementServiceProvider extends ServiceProvider
{
    public function register(): void
    {
        //
    }

    public function boot(): void
    {
        $this->app->register(RouteServiceProvider::class);

        $this->loadMigrationsFrom(__DIR__ . '/../Database/Migrations');
    }
}

