import 'package:flutter/material.dart';

class Messsageutil{
   void showSnackBar(BuildContext context, String message) {
     ScaffoldMessenger.of(context).showSnackBar(
       SnackBar(
         content: Text(message),
         duration: Duration(seconds: 2),
         backgroundColor: Colors.green,
       ),
     );
   }
void showErrorSnackBar(BuildContext context, String message){
ScaffoldMessenger.of(context).showSnackBar(
SnackBar(
content:Text(message),
duration: Duration(seconds: 2),
backgroundColor: Colors.red,
),
);
  }
}