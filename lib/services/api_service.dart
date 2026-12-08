import 'package:dio/dio.dart';
import 'package:retrofit/retrofit.dart';

part 'api_service.g.dart';

@RestApi()
abstract class ApiService {
  factory ApiService(Dio dio, {String baseUrl}) = _ApiService;

  @POST("")
  Future<dynamic> addReminder(
    @Body() Map<String, dynamic> data,
  );

  @GET("")
  Future<dynamic> getReminders(
    @Query("action") String action,
    @Query("userId") String userId, {
    @Query("token") String? token,
  });

  @POST("")
  Future<dynamic> updateReminder(
    @Body() Map<String, dynamic> data,
  );

  @POST("")
  Future<dynamic> deleteReminder(
    @Body() Map<String, dynamic> data,
  );
}
