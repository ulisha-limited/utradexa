/// Route paths. Use these constants instead of string literals.
abstract final class AppRoutes {
  static const root = '/';
  static const welcome = '/welcome';
  static const login = '/login';
  static const signUp = '/signup';
  static const forgotPassword = '/forgot-password';

  // Bottom navigation branches
  static const home = '/home';
  static const products = '/products';
  static const rfqs = '/rfqs';
  static const messages = '/messages';
  static const profile = '/profile';

  // Full-screen routes shown above the navigation shell
  static const notifications = '/notifications';
  static const becomeSupplier = '/become-supplier';
  static const completeProfile = '/complete-profile';
  static const editProfile = '/edit-profile';
  static const companyProfile = '/company-profile';
  static const newProduct = '/product/new';
  static const newRequest = '/request/new';
  static const plans = '/plans';
  static const admin = '/admin';
  static const deals = '/deals';
  static const verification = '/verify';

  static String editProduct(String id) => '/product/$id/edit';
  static String request(String id) => '/request/$id';
  static String deal(String id) => '/deal/$id';
  static String supplier(String id) => '/supplier/$id';
  static String quote(String requestId) => '/request/$requestId/quote';
  static String chat(String conversationId, {String? name}) =>
      '/chat/$conversationId'
      '${name == null ? '' : '?name=${Uri.encodeQueryComponent(name)}'}';
}
