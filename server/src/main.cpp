#include "shared_state.hpp"
#include "session.hpp"
#include "listener.hpp"

int main( int argc, char* argv[] )
{ 
  if (argc != 4)
  {
    std::cerr << 
      "Usage: websocket-server-async <address> <port> <threads>\n" <<
      "Example:\n" <<
      "    websocket-server-async 0.0.0.0 8080 1\n";
    return EXIT_FAILURE;
  }
  auto const address = net::ip::make_address(argv[1]);
  auto const port    = static_cast<unsigned short>(std::atoi(argv[2]));
  auto const threads = std::max<int>(1, std::atoi(argv[3]));

  // The io_context is required for all I/O 
  net::io_context ioc (threads);
  auto state = std::make_shared<shared_state>();

  std::make_shared<listener>(ioc, tcp::endpoint{address, port}, state) -> run();

  // Run the I/O service on the requested number of threads
  std::vector<std::jthread> v;
  v.reserve(threads - 1);
  for(auto i = threads - 1; i > 0; --i)
    v.emplace_back(
    [&ioc]
    {
      ioc.run();
    }
    );
  
  ioc.run();
    

    return EXIT_SUCCESS;
}
