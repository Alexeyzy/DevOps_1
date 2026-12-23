from django.urls import include, path
from notes import views

urlpatterns = [
    path('', views.index, name='index'),
    path('health/', views.health, name='health'),
    path('', include('django_prometheus.urls')),
]
