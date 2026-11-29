# ps-winfix 

Painel utilitário em **PowerShell (Windows Forms)** desenvolvido para agilizar rotinas de suporte técnico, manutenção preventiva, reparo do sistema e otimização segura de serviços em estações de trabalho **Windows 10/11**.

A interface executa operações pesadas em **Runspaces assíncronos** separados da thread gráfica, evitando o congelamento da janela durante tarefas demoradas como `SFC` e `DISM`.

---

## Execução Rápida (Sem Instalação)

Abra o **PowerShell como Administrador** e execute:

```powershell
irm psfix.oryanps.com.br | iex 
```