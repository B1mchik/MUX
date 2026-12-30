#pragma once


#include <algorithm>
#include <cstdlib>
#include <functional>
#include <iostream>
#include <memory>
#include <string>
#include <thread>
#include <vector>
#include <unordered_map>
#include <chrono> 
#include <mutex> 

#include "net.hpp"

// Reported error
inline
void 
fail (beast::error_code ec, char const * what)
{
  std::cerr << what << ": " << ec.message() << "\n"; 
}


