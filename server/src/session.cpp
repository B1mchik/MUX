#include "session.hpp"
#include "shared_state.hpp"
#include <boost/beast/core/bind_handler.hpp>
#include <chrono>

session::session(tcp::socket&& socket, std::shared_ptr<shared_state> state)
  : ws(std::move(socket)), state_(std::move(state))
{
}

session::~session()
{
  if (!user_id.empty()) state_ -> leave(user_id, this);
}

void
session::send
(const std::shared_ptr<const std::string> &msg)
{
  // Post our work to the strand, this ensures
  // that the members of `this` will not be
  // accessed concurrently.

  net::post
    (
      ws.get_executor(),
      beast::bind_front_handler
      (
        &session::on_send,
        shared_from_this(),
        msg
      )
    );
}

// Get correct executor
void
session::run()
{
  // Call dispatch immediately to enter the strand
  // and ensure thread-safe, collision-free handling of the new connection.

  net::dispatch(ws.get_executor(), beast::bind_front_handler(
        &session::on_run, shared_from_this()
        ));
}

// Start the asynchoronous operation
void
session::on_run()
{
  // Set default settings for the websocket
  ws.set_option(
      websocket::stream_base::timeout::suggested(
        beast::role_type::server
  ));
  
  ws.read_message_max(16u * 1024u * 1024u);

  // Set a decorator to change the Server of the handshake
  ws.set_option(
      websocket::stream_base::decorator(
        [](websocket::response_type& res)
          {
            res.set(http::field::server,
                std::string(BOOST_BEAST_VERSION_STRING) + " websocket-server-async"
                //Header of answer server
                );
          }
      )
  );

  ws.async_accept(
      beast::bind_front_handler
      (
       &session::on_accept, shared_from_this()
      )
    );
}

void
session::on_accept
(beast::error_code ec)
{
  if(ec)
    return fail(ec, "accept");
  std::cout << "client is connecting\n";
  do_read();
}

void
session::do_read()
{
  // Read message into buffer
  ws.async_read
    (
     buffer_,
     beast::bind_front_handler
     (
        &session::on_read,
        shared_from_this()
     )
    );
}

void
session::on_read
(
 beast::error_code ec,
 std::size_t bytes_transferred
)
{
  boost::ignore_unused(bytes_transferred);

  // This indicates that the session was closed
  if (ec == websocket::error::closed)
  {
    std::cout << "client exit\n";
    return ;
  }

  if (ec)
    return fail(ec, "read");

  std::string text = beast::buffers_to_string(buffer_.data());
  buffer_.consume(buffer_.size()); // clearing buffer

  if (text.size() <= 512)
    std::cout << text << '\n';
  else
    std::cout << "[" << user_id << "] payload " << text.size() << " bytes\n";
  if (ws.got_text())
    handle_message(text);

  do_read();
}

void
session::on_write
(
 beast::error_code ec,
 std::size_t bytes_transferred
)
{
  boost::ignore_unused(bytes_transferred);

  if(ec)
    return fail(ec, "write");

  // Remove sent message from the queue
  queue_.erase(queue_.begin());

  // Send the next message if queued
  if(!queue_.empty())
  {
    ws.text(true);
    ws.async_write
      (
        net::buffer(*queue_.front()),
        beast::bind_front_handler
        (
          &session::on_write,
          shared_from_this()
        )
      );
  }
}

void
session::on_send
(const std::shared_ptr<const std::string> &msg)
{
  queue_.push_back(msg);
  if (queue_.size() > 1) return;

  ws.text(true);
  ws.async_write
    (
     net::buffer(*queue_.front()),
     beast::bind_front_handler
      (
        &session::on_write,
        shared_from_this()
      )
    );
}

void
session::handle_message
(std::string_view raw)
{
  // Parse JSON without throwing exceptions
  beast::error_code ec;
  json::value val = json::parse(raw, ec);
  
  if (ec || !val.is_object())
    return send_error("invalid json");

  json::object const& obj = val.as_object();
 
  auto const* type_val = obj.if_contains("type");
  
  if (!type_val || !type_val->is_string())
    return send_error("missing type");

  auto const& type = type_val->as_string();

  if (type == "register")
  {
    if (!user_id.empty())
      return send_error("already registered");

    auto const* user_val = obj.if_contains("user");
    if (!user_val || !user_val->is_string())
      return send_error("missing user");

    std::string user = json::value_to<std::string>(*user_val);
    if (user.empty())
      return send_error("empty user");

    // Optional public key for E2EE (Stage 4)
    std::string pubkey;
    if (auto const* pk_val = obj.if_contains("pubkey"); pk_val && pk_val->is_string())
      pubkey = json::value_to<std::string>(*pk_val);

    if (!state_->join(user, pubkey, shared_from_this()))
      return send_error("username taken");

    user_id = std::move(user);
    std::cout << user_id << " joined\n";
    return;
  }

  if (type == "message")
  {
    if (user_id.empty())
      return send_error("register first");

    auto const* to_val = obj.if_contains("to");
    if (!to_val || !to_val->is_string())
      return send_error("missing to");

    auto const* payload_val = obj.if_contains("payload");
    if (!payload_val || !payload_val->is_string())
      return send_error("missing payload");

    std::string to = json::value_to<std::string>(*to_val);
    if (to.empty())
      return send_error("empty to");

    std::string id;
    if (auto const* id_val = obj.if_contains("id"); id_val && id_val->is_string())
      id = json::value_to<std::string>(*id_val);

    // Server attaches 'from' and 'ts' itself (never trust client)
    auto ts = std::chrono::duration_cast<std::chrono::milliseconds>(
        std::chrono::system_clock::now().time_since_epoch()).count();

    json::object out;
    out["type"] = "message";
    out["id"] = id;
    out["from"] = user_id;
    out["to"] = to;
    out["ts"] = ts;
    out["payload"] = payload_val->as_string();

    auto msg = std::make_shared<std::string const>(json::serialize(out));
    if (!state_->send_to(to, msg))
      send_error("user offline");

    return;
  }
  if (type == "update_profile")
  {
    if (user_id.empty())
      return send_error("register first");

    auto const* prof_val = obj.if_contains("profile");
    if (!prof_val || !prof_val->is_object())
      return send_error("missing profile");

    // Protect server RAM from oversized profile payloads (512 KiB cap)
    std::string serialized = json::serialize(prof_val->as_object());
    if (serialized.size() > 512u * 1024u)
      return send_error("profile too large");

    state_->update_profile(user_id, prof_val->as_object());
    return;
  }
  send_error("unknown type");
}

void
session::send_error
(std::string_view reason)
{
  json::object err;
  err["type"] = "error";
  err["reason"] = std::string(reason);

  send(std::make_shared<std::string const>(json::serialize(err)));
}
