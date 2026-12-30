#pragma once

#include "common.hpp"
#include <unordered_map>

class 
session; 

// Represents the shared server state
class
shared_state
{
  std::mutex mutex_;
  std::unordered_map<std::string, std::weak_ptr<session>> sessions_;
  std::unordered_map<std::string, std::string> pubkeys_; 
  std::unordered_map<std::string, json::object> profiles_;

  public: 
    explicit 
    shared_state() = default; 
    
    void
    update_profile
    (std::string const& usr, json::object profile);


    bool 
    join
    (std::string const& usr, std::string const & pubkey, std::shared_ptr<session> s);

    void
    leave
    (std::string const& usr, session const* who);
    

    bool 
    send_to
    (std::string const & to, std::shared_ptr<std::string const> const & msg);

    // Send message to all
    void 
    broadcast
    (std::shared_ptr<std::string const> const& msg);
    
    void 
    broadcast_users
    ();
};
