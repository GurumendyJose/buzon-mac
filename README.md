# Buzón para Mac

Buzón 0.3 reúne los diez correos más recientes en un widget de escritorio y un menú en la barra superior. Está escrito en Swift con SwiftUI y WidgetKit.

**La primera vez se abre en modo demo.** Puedes probar el menú con «Simular correo» y añadir el widget sin iniciar sesión en Microsoft. La compilación local muestra ejemplos independientes en el widget.

## Probar en una Mac

Para compilar necesitas macOS 14.4 o posterior y las herramientas de desarrollo de Xcode con Swift 6.2. Desde la raíz del repositorio, ejecuta en Terminal

```sh
zsh Codigo/Compilar.command
```

1. En Finder, abre `Codigo/Compilacion` y copia **Buzon.app** a **Aplicaciones**.
2. Abre la app y pulsa el sobre de la barra de menús.
3. Haz clic derecho en el escritorio, elige **Editar widgets**, busca **Buzón** y añade el tamaño grande o extragrande.

La compilación de prueba se firma localmente. Si macOS no muestra la extensión, consulta las [instrucciones de firma](LEEME.txt). También puedes abrir `Codigo/Buzon.xcodeproj` en Xcode 26, elegir el mismo equipo de desarrollo para ambos destinos y ejecutar el esquema **Buzon**.

## Outlook y privacidad

La demo utiliza remitentes y asuntos ficticios. El acceso a un buzón institucional requiere autorización de la organización y un registro en Microsoft Entra. La app solicita acceso delegado a metadatos mediante Microsoft Graph. No envía mensajes ni descarga cuerpos o adjuntos.

Para mostrar datos reales en el escritorio, la app y la extensión necesitan una firma del mismo equipo de Apple y un grupo de aplicaciones compartido. Si compartes pantalla, recuerda que el widget muestra remitentes y asuntos. La [guía técnica](Para-TI.txt) describe los permisos y la caducidad de los datos.

## Código y pruebas

- [Aplicación](Codigo/Fuentes) incluye la bandeja, el menú, los ajustes y la integración con Microsoft.
- [Widget](Codigo/Widget) contiene las vistas del escritorio y su calendario de actualización.
- [Datos compartidos](Codigo/Comun) define las filas visibles y los enlaces internos.
- [Pruebas](Codigo/Pruebas) incluye respuestas simuladas de Microsoft y validaciones de las vistas. Los comandos para ejecutarlas están al final de la [guía técnica](Para-TI.txt).
