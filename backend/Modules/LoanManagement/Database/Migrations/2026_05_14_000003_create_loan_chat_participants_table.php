<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::connection('mysql_loan')->create('loan_chat_participants', function (Blueprint $table) {
            $table->bigIncrements('id');
            $table->unsignedBigInteger('thread_id')->index();
            $table->string('participant_type'); // customer/staff/admin
            $table->unsignedBigInteger('participant_id');
            $table->string('participant_name_snapshot')->nullable();
            $table->timestamp('last_read_at')->nullable();
            $table->timestamp('joined_at')->nullable();
            $table->timestamp('left_at')->nullable();
            $table->timestamps();

            $table->unique(['thread_id', 'participant_type', 'participant_id'], 'loan_chat_participants_unique');
        });
    }

    public function down(): void
    {
        Schema::connection('mysql_loan')->dropIfExists('loan_chat_participants');
    }
};

