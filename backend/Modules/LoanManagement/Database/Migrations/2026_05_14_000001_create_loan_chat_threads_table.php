<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::connection('mysql_loan')->create('loan_chat_threads', function (Blueprint $table) {
            $table->bigIncrements('id');
            $table->string('thread_number')->nullable()->unique();
            $table->unsignedBigInteger('customer_id')->nullable()->index();
            $table->unsignedBigInteger('staff_id')->nullable()->index();
            $table->unsignedBigInteger('loan_id')->nullable()->index();
            $table->string('subject')->nullable();
            $table->string('type'); // customer_staff/customer_collector/customer_admin/staff_admin
            $table->string('status')->default('open'); // open/pending/closed
            $table->string('priority')->default('normal'); // low/normal/high/urgent
            $table->text('last_message')->nullable();
            $table->string('last_message_type')->nullable();
            $table->timestamp('last_message_at')->nullable();
            $table->integer('unread_customer_count')->default(0);
            $table->integer('unread_staff_count')->default(0);
            $table->timestamp('closed_at')->nullable();
            $table->string('closed_by')->nullable();
            $table->string('created_by_type'); // customer/staff/admin
            $table->unsignedBigInteger('created_by_id');
            $table->timestamps();
            $table->softDeletes();
        });
    }

    public function down(): void
    {
        Schema::connection('mysql_loan')->dropIfExists('loan_chat_threads');
    }
};

