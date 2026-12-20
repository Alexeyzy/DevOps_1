from django.db import connection
from django.http import JsonResponse
from django.shortcuts import redirect, render
from django.views.decorators.http import require_GET, require_http_methods
from .forms import NoteForm
from .models import Note


@require_http_methods(['GET', 'POST'])
def index(request):
    if request.method == 'POST':
        form = NoteForm(request.POST)
        if form.is_valid():
            form.save()
            return redirect('index')
    else:
        form = NoteForm()

    with connection.cursor() as cursor:
        cursor.execute('SELECT current_database()')
        database_name = cursor.fetchone()[0]

    return render(request, 'notes/index.html', {
        'form': form,
        'notes': Note.objects.order_by('-created_at', '-id'),
        'database_name': database_name,
    })


@require_GET
def health(request):
    with connection.cursor() as cursor:
        cursor.execute('SELECT 1')
        cursor.fetchone()
    return JsonResponse({'status': 'ok', 'database': 'PostgreSQL'})
