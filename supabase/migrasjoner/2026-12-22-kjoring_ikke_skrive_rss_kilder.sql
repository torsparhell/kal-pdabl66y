-- Beredskap 22.12.2026: innsamleren henter hver aktive adresse her. Kjøringene som leser fremmed e-post skal ikke kunne endre adressene.
revoke insert, update on innsamling.rss_kilder from kjoring;
