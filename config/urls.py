from django.urls import path
from notes import views

urlpatterns = [
    path('', views.index, name='index'),
    path('health/', views.health, name='health'),
]
