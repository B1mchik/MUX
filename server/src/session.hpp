#pragma once
#include "common.hpp"

class shared_state; 
// -----------------------------------------------------------------------------------
// Echoes back all received WebSocket messages
class
session : public std::enable_shared_from_this <session>
{
  websocket::stream<beast::tcp_stream> ws;
  beast::flat_buffer buffer_; // dynamic buffer based on unified continuous block of memory
  std::shared_ptr<shared_state> state_;
  std::string user_id;
  std::vector<std::shared_ptr<std::string const>> queue_;

  public:

    explicit // Preventing implicit type conversion
    session(tcp::socket&& socket, std::shared_ptr<shared_state> state);
    ~session();
    // Get correct executor
    void
    run();

    void
    send
    (std::shared_ptr<std::string const> const & msg);

  private:

    // Start the asynchoronous operation
    void
    on_run();

    void
    on_accept
    (beast::error_code ec);

    void
    do_read();

    void
    on_read
    (
     beast::error_code ec,
     std::size_t bytes_transferred
    );

    void
    on_write
    (
     beast::error_code ec,
     std::size_t bytes_transferred
    );
    
    void
    on_send
    (std::shared_ptr<std::string const> const& msg);

    void 
    handle_message
    (std::string_view raw);

    void
    send_error
    (std::string_view reason);
    
};
