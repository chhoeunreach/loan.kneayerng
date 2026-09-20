<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::connection('mysql_loan')->create('loan_chat_messages', function (Blueprint $table) {
            $table->bigIncrements('id');
            $table->unsignedBigInteger('thread_id')->index();
            $table->string('sender_type'); // customer/staff/admin
            $table->unsignedBigInteger('sender_id');
            $table->string('sender_name_snapshot')->nullable();
            $table->longText('message')->nullable();
            $table->string('message_type'); // text/image/file/audio/location/system
            $table->unsignedBigInteger('file_id')->nullable();
            $table->text('file_url')->nullable();
            $table->string('file_name')->nullable();
            $table->string('file_mime')->nullable();
            $table->unsignedBigInteger('file_size')->nullable();
            $table->integer('audio_duration_seconds')->nullable();
            $table->decimal('latitude', 10, 7)->nullable();
            $table->decimal('longitude', 10, 7)->nullable();
            $table->string('location_address')->nullable();
            $table->boolean('is_read')->default(false);
            $table->timestamp('read_at')->nullable();
            $table->json('metadata')->nullable();
            $table->timestamps();
            $table->softDeletes();
        });
    }

    public function down(): void
    {
        Schema::connection('mysql_loan')->dropIfExists('loan_chat_messages');
    }
};

