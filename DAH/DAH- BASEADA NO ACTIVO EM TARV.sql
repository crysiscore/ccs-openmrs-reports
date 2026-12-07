/*
Name - CCS LISTA DE PACIENTES COM RASTREIO DE DOENCA AVANCADA
Description -
		#   Critérios para elegiveis para rastreio de doença avançada:
		•	Inicios TARV (do período que se pretende extrair a lista),
		•	Reinicios (do período que se pretende extrair a lista),
		•	Grávidas
		•	Falências- 2 CVs consecutivas acima de 1000; Ficha Clinica
		•	Ter iniciado TB ou estar em tratamento TB no periodo( Ficha clinica)
		*   Incluir como variável
		•	último Resultado do CD4 abaixo de 200;
		•	pacientes com teste de CrAG e TB_LAM;
		•	Data de Inicio TARV;


Created By - Agnaldo  Samuel
Created Date - 29/08/2021

Modified  By - Agnaldo  Samuel
Modification Date - 04/01/2022
Modification Reason:  Novos criterios de elegibilidade

Modified  By - Agnaldo  Samuel
Modification Date - 14/05/2025
Modification Reason:
        • Retirar o CD4 como critério mas mantendo como uma variável adicional somente;
        • Acrescentar uma coluna das mulheres grávidas inscritas (considerar somente a data de inscrição no programa) no periodo de reporte
        • Manter todos os restantes critérios referentes à CV.

Modified  By - Agnaldo  Samuel
Modification Date - 14/01/2026
Modification Reason:
        • Adicionar cd4 semi-quantitativo como variável adicional


Modified  By - Agnaldo  Samuel
Modification Date - 25/02/2026
Modification Reason:
        • Bug fix- Ultimo cd4 entre o numerico seqmi-quantitativo e percentual


Modified  By - Agnaldo  Samuel
Modification Date - 18/03/2026
Modification Reason:
        • Fiz a correção do bloco para que falencia_cv só devolva pacientes quando:
	•	exista mesmo uma penúltima CV
	•	a última e a penúltima sejam obtidas de registos reais distintos
	•	a diferença entre as datas seja de pelo menos 90 dias
	•	add data de consulta de apss


Modified  By -  Pedido de Anisio e Vanda
Modification Date - 18/08/2026
Modification Reason: ( Pedido de Anisio e Vanda)
   •  Remover FR & LAB como fonte de CV  &. CD4 na DAH
   •  Alterar o Criterio de Incluzao de novo inicio para inscrição

Revisao:   Codex / Agnaldo Samuel
Change Date: 07/10/2026
- Inclusao simultanea de inscritos e inicios TARV, preservando os restantes criterios da coorte activa
- Separacao das datas globais de inscricao e inicio TARV, com agregacao dos criterios aplicaveis por paciente

Revisao:   Codex / Agnaldo Samuel
Change Date: 13/10/2026
- Remocao das CTEs para compatibilidade com o executor SQL do OpenMRS
- Separacao dos criterios INSCRITO e INICIO_TARV, com prioridade para o inicio TARV ocorrido no periodo

Revisao:   Codex / Agnaldo Samuel
Change Date: 23/11/2026
- Proveniencia e data de chegada por estado do programa ou Ficha Resumo, com inscricao local documentada
- Apresentacao simultanea de inscricao e inicio TARV no periodo, com as duas datas
- Ultima CV independente da elegibilidade por falencia e exclusao desse criterio por rastreio nos ultimos seis meses
- Selecao deterministica de CV e CD4 ate ao fim do periodo, com datas no formato dia/mes/ano

Revisao:   Agnaldo Samuel
Change Date: 03/12/2026
- Inclusao de CD4 da Ficha de Laboratorio (13), e-Lab (51) e Ficha DAH (90), alem da Ficha Clinica (6, 9)
- Inclusao do conceito 5497 para CD4 absoluto na Ficha de Laboratorio
- Validacao de 10 cenarios de CD4 em MySQL 5.6 e 8.4. Em Agosto de 2026, 8 pacientes ganharam CD4 nas tres bases testadas
*/

SELECT *
FROM
(SELECT
            inicio_real.patient_id,
			pid.identifier AS NID,
            CONCAT(IFNULL(pn.given_name,''),' ',IFNULL(pn.middle_name,''),' ',IFNULL(pn.family_name,'')) AS 'NomeCompleto',
			p.gender,
			DATE_FORMAT(p.birthdate,'%d/%m/%Y') AS birthdate ,
            ROUND(DATEDIFF(:endDate,p.birthdate)/365) idade_actual,

            CONCAT_WS(', ',
                IF(inicio_real.data_inscricao >= :startDate
                   AND inicio_real.data_inscricao < DATE_ADD(:endDate, INTERVAL 1 DAY), 'Inscrito', NULL),
                IF(inicio_real.data_inicio_tarv >= :startDate
                   AND inicio_real.data_inicio_tarv < DATE_ADD(:endDate, INTERVAL 1 DAY), 'Início TARV', NULL),
                IF(inicio_real.coorte_activa = 1
                   AND permanencia.estado_permanencia = 'REINICIO'
                   AND permanencia.data_consulta >= :startDate
                   AND permanencia.data_consulta < DATE_ADD(:endDate, INTERVAL 1 DAY), 'REINICIO_TARV', NULL),
                IF(inicio_real.coorte_activa = 1
                   AND gravida_real.data_gravida IS NOT NULL
                   AND gravida_real.data_gravida >= :startDate
                   AND gravida_real.data_gravida < DATE_ADD(:endDate, INTERVAL 1 DAY), 'GRAVIDA', NULL),
                IF(inicio_real.coorte_activa = 1
                   AND cv_ultima.concept_id = 856
                   AND cv_penultima.concept_id = 856
                   AND cv_ultima.value_numeric > 1000
                   AND cv_penultima.value_numeric > 1000
                   AND DATEDIFF(e_cv_ultima.encounter_datetime, e_cv_penultima.encounter_datetime) >= 90
                   AND NOT EXISTS (
                       SELECT 1
                       FROM encounter e
                       INNER JOIN obs o ON o.encounter_id = e.encounter_id
                       WHERE e.patient_id = inicio_real.patient_id
                         AND e.location_id = :location
                         AND e.encounter_type IN (6, 9)
                         AND e.voided = 0 AND o.voided = 0
                         AND o.concept_id IN (23951, 23952)
                         AND o.value_coded IN (664, 703)
                         AND e.encounter_datetime >= DATE_SUB(:endDate, INTERVAL 6 MONTH)
                         AND e.encounter_datetime < DATE_ADD(:endDate, INTERVAL 1 DAY)
                   ), 'FALENCIA_TERAPEUTICA', NULL),
                IF(inicio_real.coorte_activa = 1
                   AND marcado_tb.tratamento_tb = 'INICIO'
                   AND marcado_tb.data_marcado_tb >= :startDate
                   AND marcado_tb.data_marcado_tb < DATE_ADD(:endDate, INTERVAL 1 DAY), 'INICIO_TB', NULL)
            ) AS criterio_inclusao,

            DATE_FORMAT(inicio_real.data_inicio_tarv, '%d/%m/%Y') AS data_inicio,
            DATE_FORMAT(inicio_real.data_inscricao, '%d/%m/%Y') AS data_inscricao,
            CASE
                WHEN inicio_real.transferido = 1 THEN 'Transferido de'
                WHEN inicio_real.data_inscricao IS NOT NULL THEN 'Inscrito nesta US'
            END AS `Proveniência`,
            DATE_FORMAT(inicio_real.data_chegada_us, '%d/%m/%Y') AS data_chegada_us,
            weight.peso AS peso,
            CASE cd4_obs.concept_id
                WHEN 1695 THEN CAST(cd4_obs.value_numeric AS CHAR)
                WHEN 5497 THEN CAST(cd4_obs.value_numeric AS CHAR)
                WHEN 730 THEN CONCAT(cd4_obs.value_numeric, '%')
                WHEN 165515 THEN IF(cd4_obs.value_coded = 165513, '<= 200', '> 200')
            END AS cd4,
            DATE_FORMAT(e_cd4_obs.encounter_datetime, '%d/%m/%Y') AS data_cd4,
            CASE cd4_obs.concept_id
                WHEN 1695 THEN 'NUMERICO'
                WHEN 5497 THEN 'NUMERICO'
                WHEN 730 THEN 'PERCENTUAL'
                WHEN 165515 THEN 'QUALITATIVO'
            END AS tipo_cd4,
            DATE_FORMAT(e_cv_ultima.encounter_datetime, '%d/%m/%Y') AS data_ult_cv,
            IF(cv_ultima.concept_id = 856, cv_ultima.value_numeric, NULL) AS ult_cv,
            IF(cv_penultima.concept_id = 856, cv_penultima.value_numeric, NULL) AS penult_cv,
            DATE_FORMAT(ult_ped_cv.data_pedido_cv, '%d/%m/%Y') AS data_pedido_cv,
            DATE_FORMAT(e_cv_penultima.encounter_datetime, '%d/%m/%Y') AS data_penult_cv,
            IF(cv_ultima.concept_id = 1305, cv_ultima.value_coded, NULL) AS ult_cv_qualitativa,
            IF(cv_penultima.concept_id = 1305, cv_penultima.value_coded, NULL) AS penult_cv_qualitativa,
            IF(e_cv_ultima.encounter_datetime >= :startDate
               AND e_cv_ultima.encounter_datetime < DATE_ADD(:endDate, INTERVAL 1 DAY), 1, 0) AS ult_cv_no_periodo,
            keypop.populacaochave,
             permanencia.estado_permanencia,
			DATE_FORMAT(permanencia.data_consulta, '%d/%m/%Y') AS data_reinicio,
            linha_terapeutica.linhat AS linhaterapeutica,
            tipo_dispensa.tipodispensa,
			tb_lam.resul_tb_lam,
			DATE_FORMAT(tb_lam.data_result,'%d/%m/%Y') AS data_tb_lam,
            tb_crag.resul_tb_crag,
            DATE_FORMAT(tb_crag.data_result,'%d/%m/%Y')  AS data_tb_crag,
			marcado_tb.tratamento_tb,
			DATE_FORMAT(  marcado_tb.data_marcado_tb , '%d/%m/%Y') AS data_marcado_tb,
            DATE_FORMAT(regime.data_regime,'%d/%m/%Y') AS data_regime,
            DATE_FORMAT(gravida_real.data_gravida,'%d/%m/%Y') AS data_gravida,
			DATE_FORMAT(lactante_real.date_enrolled,'%d/%m/%Y') AS data_lactante,
            DATE_FORMAT(ultimoFila.encounter_datetime,'%d/%m/%Y') AS data_ult_levantamento,
			DATE_FORMAT(ultimoFila.value_datetime,'%d/%m/%Y')   AS proximo_marcado,
            DATE_FORMAT(ult_vis.encounter_datetime,'%d/%m/%Y') AS data_ult_visita,
            DATE_FORMAT(ult_seguimento.encounter_datetime ,'%d/%m/%Y') AS data_ult_visita_2,
            DATE_FORMAT(ult_seguimento.value_datetime,'%d/%m/%Y') AS data_proxima_visita,
           DATE_FORMAT(ult_apss.encounter_datetime ,'%d/%m/%Y') AS data_ult_apss,
            DATE_FORMAT(ult_apss.value_datetime,'%d/%m/%Y') AS data_proxima_apss,
			telef.value AS telefone,
            regime.ultimo_regime,
			-- IF(gaaac.member_id IS NULL,'NÃO','SIM') emgaac,
            pad3.county_district AS 'Distrito',
			pad3.address2 AS 'Padministrativo',
			pad3.address6 AS 'Localidade',
			pad3.address5 AS 'Bairro',
			pad3.address1 AS 'PontoReferencia'


	FROM (select base_inicio.patient_id,
                 max(base_inicio.data_inicio) data_inicio,
                 max(base_inicio.coorte_activa) coorte_activa,
                 min(base_inicio.data_inscricao) data_inscricao,
                 min(base_inicio.data_inicio_tarv) data_inicio_tarv,
                 max(base_inicio.transferido) transferido,
                 max(base_inicio.data_chegada_us) data_chegada_us
          from (
              select patient_id,
                     data_inicio,
                     1 AS coorte_activa,
                     NULL AS data_inscricao,
                     NULL AS data_inicio_tarv,
                     0 AS transferido,
                     NULL AS data_chegada_us
              from (select inicio_fila_seg_prox.*,
                       -- GREATEST(COALESCE(data_fila, data_seguimento), COALESCE(data_seguimento, data_fila))    data_usar_c,
                           data_fila    data_usar_c,
                       /* GREATEST(COALESCE(data_proximo_lev, data_proximo_seguimento, data_recepcao_levantou30),
                                COALESCE(data_proximo_seguimento, data_proximo_lev, data_recepcao_levantou30),
                                COALESCE(data_recepcao_levantou30, data_proximo_seguimento, data_proximo_lev)) data_usar*/
             GREATEST(COALESCE(data_proximo_lev, data_recepcao_levantou30),
                                COALESCE( data_proximo_lev, data_recepcao_levantou30),
                                COALESCE(data_recepcao_levantou30, data_proximo_lev)) data_usar
                from (select inicio_fila_seg.*,
                             max(obs_fila.value_datetime)                      data_proximo_lev,
                             /*max(obs_seguimento.value_datetime)                data_proximo_seguimento, */
                             date_add(data_recepcao_levantou, interval 30 day) data_recepcao_levantou30
                      from (select inicio.*,
                                   saida.data_estado,
                                   max_fila.data_fila,
                                   /* max_consulta.data_seguimento, */
                                   max_recepcao.data_recepcao_levantou
                            from (select patient_id, min(data_inicio) data_inicio
                                  from (select p.patient_id, min(e.encounter_datetime) data_inicio
                                        from patient p
                                                 inner join person pe on pe.person_id = p.patient_id
                                                 inner join encounter e on p.patient_id = e.patient_id
                                                 inner join obs o on o.encounter_id = e.encounter_id
                                        where e.voided = 0
                                          and o.voided = 0
                                          and p.voided = 0
                                          and pe.voided = 0
                                          and e.encounter_type in (18, 6, 9)
                                          and o.concept_id = 1255
                                          and o.value_coded = 1256
                                          and e.encounter_datetime <= :endDate
                                          and e.location_id = :location
                                        group by p.patient_id
                                        union

                                        select p.patient_id, min(value_datetime) data_inicio
                                        from patient p
                                                 inner join person pe on pe.person_id = p.patient_id
                                                 inner join encounter e on p.patient_id = e.patient_id
                                                 inner join obs o on e.encounter_id = o.encounter_id
                                        where p.voided = 0
                                          and pe.voided = 0
                                          and e.voided = 0
                                          and o.voided = 0
                                          and e.encounter_type in (18, 6, 9, 53)
                                          and o.concept_id = 1190
                                          and o.value_datetime is not null
                                          and o.value_datetime <= :endDate
                                          and e.location_id = :location
                                        group by p.patient_id
                                        union

                                        select pg.patient_id, min(date_enrolled) data_inicio
                                        from patient p
                                                 inner join person pe on pe.person_id = p.patient_id
                                                 inner join patient_program pg on p.patient_id = pg.patient_id
                                        where pg.voided = 0
                                          and p.voided = 0
                                          and pe.voided = 0
                                          and program_id = 2
                                          and date_enrolled <= :endDate
                                          and location_id = :location
                                        group by pg.patient_id
                                        union

                                        select e.patient_id, MIN(e.encounter_datetime) AS data_inicio
                                        FROM patient p
                                                 inner join person pe on pe.person_id = p.patient_id
                                                 inner join encounter e on p.patient_id = e.patient_id
                                        WHERE p.voided = 0
                                          and pe.voided = 0
                                          and e.encounter_type = 18
                                          AND e.voided = 0
                                          and e.encounter_datetime <= :endDate
                                          and e.location_id = :location
                                        GROUP BY p.patient_id
                                        union

                                        select p.patient_id, min(value_datetime) data_inicio
                                        from patient p
                                                 inner join person pe on pe.person_id = p.patient_id
                                                 inner join encounter e on p.patient_id = e.patient_id
                                                 inner join obs o on e.encounter_id = o.encounter_id
                                        where p.voided = 0
                                          and pe.voided = 0
                                          and e.voided = 0
                                          and o.voided = 0
                                          and e.encounter_type = 52
                                          and o.concept_id = 23866
                                          and o.value_datetime is not null
                                          and o.value_datetime <= :endDate
                                          and e.location_id = :location
                                        group by p.patient_id) inicio_real
                                  group by patient_id) inicio
                                     left join
                                 (select patient_id, max(data_estado) data_estado
                                  from (select distinct max_estado.patient_id, max_estado.data_estado
                                        from (select pg.patient_id,
                                                     max(ps.start_date) data_estado
                                              from patient p
                                                       inner join person pe on pe.person_id = p.patient_id
                                                       inner join patient_program pg on p.patient_id = pg.patient_id
                                                       inner join patient_state ps on pg.patient_program_id = ps.patient_program_id
                                              where pg.voided = 0
                                                and ps.voided = 0
                                                and p.voided = 0
                                                and pe.voided = 0
                                                and pg.program_id = 2
                                                and ps.start_date <= :endDate
                                                and pg.location_id = :location
                                              group by pg.patient_id) max_estado
                                                 inner join patient_program pp on pp.patient_id = max_estado.patient_id
                                                 inner join patient_state ps
                                                            on ps.patient_program_id = pp.patient_program_id and
                                                               ps.start_date = max_estado.data_estado
                                        where pp.program_id = 2
                                          and ps.state in (8, 10)
                                          and pp.voided = 0
                                          and ps.voided = 0
                                          and pp.location_id = :location
                                        union
                                        select p.patient_id,
                                               max(o.obs_datetime) data_estado
                                        from patient p
                                                 inner join person pe on pe.person_id = p.patient_id
                                                 inner join encounter e on p.patient_id = e.patient_id
                                                 inner join obs o on e.encounter_id = o.encounter_id
                                        where e.voided = 0
                                          and o.voided = 0
                                          and p.voided = 0
                                          and pe.voided = 0
                                          and e.encounter_type in (53, 6)
                                          and o.concept_id in (6272, 6273)
                                          and o.value_coded in (1366, 1709)
                                          and o.obs_datetime <= :endDate
                                          and e.location_id = :location
                                        group by p.patient_id
                                        union
                                        select person_id as patient_id, death_date as data_estado
                                        from person
                                        where dead = 1
                                          and voided = 0
                                          and death_date is not null
                                          and death_date <= :endDate
                                        union
                                        select p.patient_id,
                                               max(obsObito.obs_datetime) data_estado
                                        from patient p
                                                 inner join person pe on pe.person_id = p.patient_id
                                                 inner join encounter e on p.patient_id = e.patient_id
                                                 inner join obs obsObito on e.encounter_id = obsObito.encounter_id
                                        where e.voided = 0
                                          and p.voided = 0
                                          and pe.voided = 0
                                          and obsObito.voided = 0
                                          and e.encounter_type in (21, 36, 37)
                                          and e.encounter_datetime <= :endDate
                                          and e.location_id = :location
                                          and obsObito.concept_id in (2031, 23944, 23945)
                                          and obsObito.value_coded = 1366
                                        group by p.patient_id

                                        union

                                        select saidas_por_transferencia.patient_id, data_estado
                                        from (select saidas_por_transferencia.patient_id, max(data_estado) data_estado
                                              from (select distinct max_estado.patient_id, max_estado.data_estado
                                                    from (select pg.patient_id, max(ps.start_date) data_estado
                                                          from patient p
                                                                   inner join person pe on pe.person_id = p.patient_id
                                                                   inner join patient_program pg on p.patient_id = pg.patient_id
                                                                   inner join patient_state ps on pg.patient_program_id = ps.patient_program_id
                                                          where pg.voided = 0
                                                            and ps.voided = 0
                                                            and p.voided = 0
                                                            and pe.voided = 0
                                                            and pg.program_id = 2
                                                            and ps.start_date <= :endDate
                                                            and pg.location_id = :location
                                                          group by pg.patient_id) max_estado
                                                             inner join patient_program pp on pp.patient_id = max_estado.patient_id
                                                             inner join patient_state ps on ps.patient_program_id =
                                                                                            pp.patient_program_id and
                                                                                            ps.start_date =
                                                                                            max_estado.data_estado
                                                    where pp.program_id = 2
                                                      and ps.state = 7
                                                      and pp.voided = 0
                                                      and ps.voided = 0
                                                      and pp.location_id = :location

                                                    union

                                                    select p.patient_id, max(o.obs_datetime) data_estado
                                                    from patient p
                                                             inner join person pe on pe.person_id = p.patient_id
                                                             inner join encounter e on p.patient_id = e.patient_id
                                                             inner join obs o on e.encounter_id = o.encounter_id
                                                    where e.voided = 0
                                                      and o.voided = 0
                                                      and p.voided = 0
                                                      and pe.voided = 0
                                                      and e.encounter_type in (53, 6)
                                                      and o.concept_id in (6272, 6273)
                                                      and o.value_coded = 1706
                                                      and o.obs_datetime <= :endDate
                                                      and e.location_id = :location
                                                    group by p.patient_id

                                                    union

                                                    select ultimaBusca.patient_id, ultimaBusca.data_estado
                                                    from (select p.patient_id, max(e.encounter_datetime) data_estado
                                                          from patient p
                                                                   inner join person pe on pe.person_id = p.patient_id
                                                                   inner join encounter e on p.patient_id = e.patient_id
                                                                   inner join obs o on o.encounter_id = e.encounter_id
                                                          where e.voided = 0
                                                            and p.voided = 0
                                                            and pe.voided = 0
                                                            and e.encounter_datetime <= :endDate
                                                            and e.encounter_type = 21
                                                            and e.location_id = :location
                                                          group by p.patient_id) ultimaBusca
                                                             inner join encounter e on e.patient_id = ultimaBusca.patient_id
                                                             inner join obs o on o.encounter_id = e.encounter_id
                                                    where e.encounter_type = 21
                                                      and o.voided = 0
                                                      and o.concept_id = 2016
                                                      and o.value_coded in (1706, 23863)
                                                      and ultimaBusca.data_estado = e.encounter_datetime
                                                      and e.location_id = :location) saidas_por_transferencia
                                              group by patient_id) saidas_por_transferencia
                                                 left join
                                             (select patient_id, max(data_ultimo_levantamento) data_ultimo_levantamento
                                              from (select ultimo_fila.patient_id,
                                                           date_add(obs_fila.value_datetime, interval 1 day) data_ultimo_levantamento
                                                    from (select p.patient_id, max(encounter_datetime) data_fila
                                                          from patient p
                                                                   inner join person pe on pe.person_id = p.patient_id
                                                                   inner join encounter e on e.patient_id = p.patient_id
                                                          where p.voided = 0
                                                            and pe.voided = 0
                                                            and e.voided = 0
                                                            and e.encounter_type = 18
                                                            and e.location_id = :location
                                                            and e.encounter_datetime <= :endDate
                                                          group by p.patient_id) ultimo_fila
                                                             left join
                                                         obs obs_fila on obs_fila.person_id = ultimo_fila.patient_id
                                                             and obs_fila.voided = 0
                                                             and obs_fila.obs_datetime = ultimo_fila.data_fila
                                                             and obs_fila.concept_id = 5096
                                                             and obs_fila.location_id = :location

                                                    union

                                                    select p.patient_id,
                                                           date_add(max(value_datetime), interval 31 day) data_ultimo_levantamento
                                                    from patient p
                                                             inner join person pe on pe.person_id = p.patient_id
                                                             inner join encounter e on p.patient_id = e.patient_id
                                                             inner join obs o on e.encounter_id = o.encounter_id
                                                    where p.voided = 0
                                                      and pe.voided = 0
                                                      and e.voided = 0
                                                      and o.voided = 0
                                                      and e.encounter_type = 52
                                                      and o.concept_id = 23866
                                                      and o.value_datetime is not null
                                                      and e.location_id = :location
                                                      and o.value_datetime <= :endDate
                                                    group by p.patient_id) ultimo_levantamento
                                              group by patient_id) ultimo_levantamento
                                             on saidas_por_transferencia.patient_id = ultimo_levantamento.patient_id
                                        where ultimo_levantamento.data_ultimo_levantamento <= :endDate) allSaida
                                  group by patient_id) saida on inicio.patient_id = saida.patient_id
                                     left join
                                 (select p.patient_id, max(encounter_datetime) data_fila
                                  from patient p
                                           inner join person pe on pe.person_id = p.patient_id
                                           inner join encounter e on e.patient_id = p.patient_id
                                  where p.voided = 0
                                    and pe.voided = 0
                                    and e.voided = 0
                                    and e.encounter_type = 18
                                    and e.location_id = :location
                                    and e.encounter_datetime <= :endDate
                                  group by p.patient_id) max_fila on inicio.patient_id = max_fila.patient_id
                                   /*  left join
                                 (select p.patient_id, max(encounter_datetime) data_seguimento
                                  from patient p
                                           inner join person pe on pe.person_id = p.patient_id
                                           inner join encounter e on e.patient_id = p.patient_id
                                  where p.voided = 0
                                    and pe.voided = 0
                                    and e.voided = 0
                                    and e.encounter_type in (6, 9)
                                    and e.location_id = :location
                                    and e.encounter_datetime <= :endDate
                                  group by p.patient_id) max_consulta on inicio.patient_id = max_consulta.patient_id */
                                     left join
                                 (select p.patient_id, max(value_datetime) data_recepcao_levantou
                                  from patient p
                                           inner join person pe on pe.person_id = p.patient_id
                                           inner join encounter e on p.patient_id = e.patient_id
                                           inner join obs o on e.encounter_id = o.encounter_id
                                  where p.voided = 0
                                    and pe.voided = 0
                                    and e.voided = 0
                                    and o.voided = 0
                                    and e.encounter_type = 52
                                    and o.concept_id = 23866
                                    and o.value_datetime is not null
                                    and o.value_datetime <= :endDate
                                    and e.location_id = :location
                                  group by p.patient_id) max_recepcao on inicio.patient_id = max_recepcao.patient_id
                            group by inicio.patient_id) inicio_fila_seg
                               left join
                           obs obs_fila on obs_fila.person_id = inicio_fila_seg.patient_id
                               and obs_fila.voided = 0
                               and obs_fila.obs_datetime = inicio_fila_seg.data_fila
                               and obs_fila.concept_id = 5096
                               and obs_fila.location_id = :location
                        /*   left join
                           obs obs_seguimento on obs_seguimento.person_id = inicio_fila_seg.patient_id
                               and obs_seguimento.voided = 0
                               and obs_seguimento.obs_datetime = inicio_fila_seg.data_seguimento
                               and obs_seguimento.concept_id = 1410
                               and obs_seguimento.location_id = :location */
                      group by inicio_fila_seg.patient_id) inicio_fila_seg_prox
                group by patient_id) coorte12meses_final
          where (data_estado is null or (data_estado is not null and data_usar_c > data_estado))
            and date_add(data_usar, interval 28 day) >= :endDate

              UNION ALL

              SELECT origem.patient_id,
                     NULL AS data_inicio,
                     0 AS coorte_activa,
                     IF(MAX(origem.transferido) = 1, NULL, MIN(origem.data_inscricao)) AS data_inscricao,
                     NULL AS data_inicio_tarv,
                     MAX(origem.transferido) AS transferido,
                     COALESCE(MAX(origem.chegada_programa), MAX(origem.chegada_fr)) AS data_chegada_us
              FROM (
                  SELECT pg.patient_id, pg.date_enrolled AS data_inscricao,
                         0 AS transferido, NULL AS chegada_programa, NULL AS chegada_fr
                  FROM patient_program pg
                  WHERE pg.voided = 0 AND pg.program_id = 1 AND pg.location_id = :location
                    AND pg.date_enrolled < DATE_ADD(:endDate, INTERVAL 1 DAY)

                  UNION ALL

                  SELECT pg.patient_id,
                         IF(ps.state = 1 AND pg.date_enrolled IS NULL, ps.start_date, NULL),
                         IF(ps.state IN (28, 29), 1, 0),
                         IF(ps.state IN (28, 29), ps.start_date, NULL),
                         NULL
                  FROM patient_program pg
                  INNER JOIN patient_state ps ON ps.patient_program_id = pg.patient_program_id
                  WHERE pg.voided = 0 AND ps.voided = 0 AND pg.location_id = :location
                    AND ((pg.program_id = 1 AND ps.state IN (1, 28))
                         OR (pg.program_id = 2 AND ps.state = 29))
                    AND COALESCE(ps.start_date, pg.date_enrolled, ps.date_created)
                        < DATE_ADD(:endDate, INTERVAL 1 DAY)

                  UNION ALL

                  /* A data de abertura da FR aproxima a chegada quando houver transferencia. */
                  SELECT e.patient_id,
                         IF(t.obs_id IS NULL, d.value_datetime, NULL),
                         IF(t.obs_id IS NULL, 0, 1),
                         NULL,
                         IF(t.obs_id IS NOT NULL, d.value_datetime, NULL)
                  FROM encounter e
                  LEFT JOIN obs t ON t.encounter_id = e.encounter_id
                      AND t.voided = 0 AND t.concept_id = 1369 AND t.value_coded = 1065
                  LEFT JOIN obs d ON d.encounter_id = e.encounter_id
                      AND d.voided = 0 AND d.concept_id = 23891
                      AND d.value_datetime < DATE_ADD(:endDate, INTERVAL 1 DAY)
                  WHERE e.voided = 0 AND e.encounter_type = 53 AND e.location_id = :location
                    AND e.encounter_datetime < DATE_ADD(:endDate, INTERVAL 1 DAY)
                    AND (t.obs_id IS NOT NULL OR d.obs_id IS NOT NULL)
              ) origem
              INNER JOIN patient p ON p.patient_id = origem.patient_id AND p.voided = 0
              INNER JOIN person pe ON pe.person_id = origem.patient_id AND pe.voided = 0
              GROUP BY origem.patient_id

              UNION ALL

              SELECT evidencias_inicio.patient_id,
                     NULL AS data_inicio,
                     0 AS coorte_activa,
                     NULL AS data_inscricao,
                     MIN(evidencias_inicio.data_inicio_tarv) AS data_inicio_tarv,
                     0 AS transferido,
                     NULL AS data_chegada_us
              FROM (
                  /* Gestao de TARV = iniciar. */
                  SELECT e.patient_id,
                         MIN(e.encounter_datetime) AS data_inicio_tarv
                  FROM patient p
                  INNER JOIN person pe
                          ON pe.person_id = p.patient_id
                         AND pe.voided = 0
                  INNER JOIN encounter e
                          ON e.patient_id = p.patient_id
                         AND e.voided = 0
                  INNER JOIN obs o
                          ON o.encounter_id = e.encounter_id
                         AND o.voided = 0
                  WHERE p.voided = 0
                    AND e.encounter_type IN (6, 9, 18)
                    AND o.concept_id = 1255
                    AND o.value_coded = 1256
                    AND e.location_id = :location
                    AND e.encounter_datetime < DATE_ADD(:endDate, INTERVAL 1 DAY)
                  GROUP BY e.patient_id

                  UNION ALL

                  /* Data de inicio TARV registada em observacao. */
                  SELECT e.patient_id,
                         MIN(o.value_datetime) AS data_inicio_tarv
                  FROM patient p
                  INNER JOIN person pe
                          ON pe.person_id = p.patient_id
                         AND pe.voided = 0
                  INNER JOIN encounter e
                          ON e.patient_id = p.patient_id
                         AND e.voided = 0
                  INNER JOIN obs o
                          ON o.encounter_id = e.encounter_id
                         AND o.voided = 0
                  WHERE p.voided = 0
                    AND e.encounter_type IN (6, 9, 18, 53)
                    AND o.concept_id = 1190
                    AND o.value_datetime IS NOT NULL
                    AND e.location_id = :location
                    AND o.value_datetime < DATE_ADD(:endDate, INTERVAL 1 DAY)
                  GROUP BY e.patient_id

                  UNION ALL

                  /* Inscricao no programa TARV-TRATAMENTO. */
                  SELECT pg.patient_id,
                         MIN(pg.date_enrolled) AS data_inicio_tarv
                  FROM patient p
                  INNER JOIN person pe
                          ON pe.person_id = p.patient_id
                         AND pe.voided = 0
                  INNER JOIN patient_program pg
                          ON pg.patient_id = p.patient_id
                         AND pg.voided = 0
                  WHERE p.voided = 0
                    AND pg.program_id = 2
                    AND pg.location_id = :location
                    AND pg.date_enrolled < DATE_ADD(:endDate, INTERVAL 1 DAY)
                  GROUP BY pg.patient_id

                  UNION ALL

                  /* Primeiro levantamento na farmacia. */
                  SELECT e.patient_id,
                         MIN(e.encounter_datetime) AS data_inicio_tarv
                  FROM patient p
                  INNER JOIN person pe
                          ON pe.person_id = p.patient_id
                         AND pe.voided = 0
                  INNER JOIN encounter e
                          ON e.patient_id = p.patient_id
                         AND e.voided = 0
                  WHERE p.voided = 0
                    AND e.encounter_type = 18
                    AND e.location_id = :location
                    AND e.encounter_datetime < DATE_ADD(:endDate, INTERVAL 1 DAY)
                  GROUP BY e.patient_id

                  UNION ALL

                  /* Primeiro levantamento registado no master card. */
                  SELECT e.patient_id,
                         MIN(o.value_datetime) AS data_inicio_tarv
                  FROM patient p
                  INNER JOIN person pe
                          ON pe.person_id = p.patient_id
                         AND pe.voided = 0
                  INNER JOIN encounter e
                          ON e.patient_id = p.patient_id
                         AND e.voided = 0
                  INNER JOIN obs o
                          ON o.encounter_id = e.encounter_id
                         AND o.voided = 0
                  WHERE p.voided = 0
                    AND e.encounter_type = 52
                    AND o.concept_id = 23866
                    AND o.value_datetime IS NOT NULL
                    AND e.location_id = :location
                    AND o.value_datetime < DATE_ADD(:endDate, INTERVAL 1 DAY)
                  GROUP BY e.patient_id
              ) evidencias_inicio
              GROUP BY evidencias_inicio.patient_id
          ) base_inicio
          group by base_inicio.patient_id
          having coorte_activa = 1
              OR (data_inscricao >= :startDate
                  AND data_inscricao < DATE_ADD(:endDate, INTERVAL 1 DAY))
              OR (data_inicio_tarv >= :startDate
                  AND data_inicio_tarv < DATE_ADD(:endDate, INTERVAL 1 DAY))
)inicio_real
		INNER JOIN person p ON p.person_id=inicio_real.patient_id

		LEFT JOIN
			(	SELECT pad1.*
				FROM person_address pad1
				INNER JOIN
				(
					SELECT person_id,MIN(person_address_id) id
					FROM person_address
					WHERE voided=0
					GROUP BY person_id
				) pad2
				WHERE pad1.person_id=pad2.person_id AND pad1.person_address_id=pad2.id
			) pad3 ON pad3.person_id=inicio_real.patient_id
			LEFT JOIN
			(	SELECT pn1.*
				FROM person_name pn1
				INNER JOIN
				(
					SELECT person_id,MIN(person_name_id) id
					FROM person_name
					WHERE voided=0
					GROUP BY person_id
				) pn2
				WHERE pn1.person_id=pn2.person_id AND pn1.person_name_id=pn2.id
			) pn ON pn.person_id=inicio_real.patient_id
			LEFT JOIN
			(       SELECT pid1.*
					FROM patient_identifier pid1
					INNER JOIN
					(
						SELECT patient_id,MIN(patient_identifier_id) id
						FROM patient_identifier
						WHERE voided=0
						GROUP BY patient_id
					) pid2
					WHERE pid1.patient_id=pid2.patient_id AND pid1.patient_identifier_id=pid2.id
			) pid ON pid.patient_id=inicio_real.patient_id
		LEFT JOIN
			(

				SELECT 	e.patient_id,
						CASE o.value_coded
						WHEN 1703 THEN 'AZT+3TC+EFV'
						WHEN 6100 THEN 'AZT+3TC+LPV/r'
						WHEN 1651 THEN 'AZT+3TC+NVP'
						WHEN 6324 THEN 'TDF+3TC+EFV'
						WHEN 6104 THEN 'ABC+3TC+EFV'
						WHEN 23784 THEN 'TDF+3TC+DTG'
						WHEN 23786 THEN 'ABC+3TC+DTG'
						WHEN 6116 THEN 'AZT+3TC+ABC'
						WHEN 6106 THEN 'ABC+3TC+LPV/r'
						WHEN 6105 THEN 'ABC+3TC+NVP'
						WHEN 6108 THEN 'TDF+3TC+LPV/r'
						WHEN 23790 THEN 'TDF+3TC+LPV/r+RTV'
						WHEN 23791 THEN 'TDF+3TC+ATV/r'
						WHEN 23792 THEN 'ABC+3TC+ATV/r'
						WHEN 23793 THEN 'AZT+3TC+ATV/r'
						WHEN 23795 THEN 'ABC+3TC+ATV/r+RAL'
						WHEN 23796 THEN 'TDF+3TC+ATV/r+RAL'
						WHEN 23801 THEN 'AZT+3TC+RAL'
						WHEN 23802 THEN 'AZT+3TC+DRV/r'
						WHEN 23815 THEN 'AZT+3TC+DTG'
						WHEN 6329 THEN 'TDF+3TC+RAL+DRV/r'
						WHEN 23797 THEN 'ABC+3TC+DRV/r+RAL'
						WHEN 23798 THEN '3TC+RAL+DRV/r'
						WHEN 23803 THEN 'AZT+3TC+RAL+DRV/r'
						WHEN 6243 THEN 'TDF+3TC+NVP'
						WHEN 6103 THEN 'D4T+3TC+LPV/r'
						WHEN 792 THEN 'D4T+3TC+NVP'
						WHEN 1827 THEN 'D4T+3TC+EFV'
						WHEN 6102 THEN 'D4T+3TC+ABC'
						WHEN 1311 THEN 'ABC+3TC+LPV/r'
						WHEN 1312 THEN 'ABC+3TC+NVP'
						WHEN 1313 THEN 'ABC+3TC+EFV'
						WHEN 1314 THEN 'AZT+3TC+LPV/r'
						WHEN 1315 THEN 'TDF+3TC+EFV'
						WHEN 6330 THEN 'AZT+3TC+RAL+DRV/r'
						WHEN 6102 THEN 'D4T+3TC+ABC'
						WHEN 6325 THEN 'D4T+3TC+ABC+LPV/r'
						WHEN 6326 THEN 'AZT+3TC+ABC+LPV/r'
						WHEN 6327 THEN 'D4T+3TC+ABC+EFV'
						WHEN 6328 THEN 'AZT+3TC+ABC+EFV'
						WHEN 6109 THEN 'AZT+DDI+LPV/r'
						WHEN 6329 THEN 'TDF+3TC+RAL+DRV/r'
						WHEN 21163 THEN 'AZT+3TC+LPV/r'
						WHEN 23799 THEN 'TDF+3TC+DTG'
						WHEN 23800 THEN 'ABC+3TC+DTG'
						ELSE 'OUTRO' END AS ultimo_regime,
						e.encounter_datetime data_regime,
                        o.value_coded
				FROM 	encounter e
                INNER JOIN
                         ( SELECT e.patient_id,MAX(encounter_datetime) encounter_datetime
                         FROM encounter e
                         INNER JOIN obs o ON e.encounter_id=o.encounter_id
                         WHERE 	encounter_type in (6,9) AND e.voided=0 AND o.voided=0 and o.concept_id=1087 and
                                o.value_coded is not null
                         GROUP BY e.patient_id
                         ) ult_seg
				ON e.patient_id=ult_seg.patient_id
                INNER JOIN obs o ON o.encounter_id=e.encounter_id
				WHERE  ult_seg.encounter_datetime = e.encounter_datetime AND
                        encounter_type in (6,9) AND e.voided=0 AND o.voided=0 AND
						o.concept_id=1087 AND e.location_id=:location

			) regime ON regime.patient_id=inicio_real.patient_id


		LEFT JOIN
		(SELECT ultimavisita.patient_id,ultimavisita.encounter_datetime,o.value_datetime,e.location_id
			FROM

			(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime
				FROM 	encounter e
				WHERE 	e.voided=0  AND e.encounter_type=18 AND e.location_id=:location
				GROUP BY e.patient_id
			) ultimavisita
			INNER JOIN encounter e ON e.patient_id=ultimavisita.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=5096 AND o.voided=0 AND e.encounter_datetime=ultimavisita.encounter_datetime AND
			e.encounter_type=18 AND e.location_id=:location
		) ultimoFila ON ultimoFila.patient_id=inicio_real.patient_id

		LEFT JOIN
		(
			SELECT 	pg.patient_id
			FROM 	patient p INNER JOIN patient_program pg ON p.patient_id=pg.patient_id
			WHERE 	pg.voided=0 AND p.voided=0 AND program_id=2 AND date_enrolled<=:endDate AND location_id=:location
		) programa ON programa.patient_id=inicio_real.patient_id
		LEFT JOIN
		(
			SELECT 	patient_id, MAX(encounter_datetime) dataRegisto
			FROM 	encounter
			WHERE 	encounter_type = 52 AND voided=0
			GROUP BY patient_id
		) mastercard ON mastercard.patient_id = inicio_real.patient_id
        /** **********************   CCU Rastreio  ********************************** **/
	     LEFT JOIN
		(
			SELECT 	patient_id, MAX(encounter_datetime) dataRegisto
			FROM 	encounter
			WHERE 	encounter_type = 28 AND form_id = 122 AND voided = 0
			GROUP BY patient_id
		) ccu_rastreio ON ccu_rastreio.patient_id = inicio_real.patient_id

		LEFT JOIN
		(
			SELECT 	patient_id, MAX(encounter_datetime) dataRegisto
			FROM 	encounter
			WHERE 	encounter_type = 53 AND form_id = 165 AND voided=0
			GROUP BY patient_id
		) mastercardFResumo ON mastercardFResumo.patient_id = inicio_real.patient_id

		LEFT JOIN
		(
			SELECT 	patient_id, MAX(encounter_datetime) dataRegisto
			FROM 	encounter
			WHERE 	encounter_type IN (6,9) AND form_id = 163 AND voided=0
			GROUP BY patient_id
		) mastercardFClinica ON mastercardFClinica.patient_id = inicio_real.patient_id

		LEFT JOIN
		(
             SELECT e.patient_id, ult_apss.dataRegisto,o.value_datetime
			  FROM    encounter e  INNER JOIN
              (
				SELECT 	patient_id, MAX(encounter_datetime) dataRegisto
						FROM 	encounter
						WHERE 	encounter_type IN (34,35) AND form_id = 164 AND voided=0
						GROUP BY patient_id
               ) ult_apss
			ON e.patient_id = ult_apss.patient_id
            INNER JOIN obs o ON o.encounter_id =e.encounter_id
            WHERE e.encounter_type IN (34,35)
             AND ult_apss.dataRegisto = e.encounter_datetime
             AND o.voided=0 AND o.concept_id = 6310
             GROUP BY patient_id
		) mastercardFAPSS ON mastercardFAPSS.patient_id = inicio_real.patient_id
     /************************* TB LAM  **********************************************/
         LEFT JOIN (SELECT
        e.patient_id,
            CASE o.value_coded
                WHEN 664 THEN 'NEGATIVO'
                WHEN 703 THEN 'POSITIVO'
                ELSE ''
            END AS resul_tb_lam,
            encounter_datetime AS data_result
    FROM
        (SELECT
        e.patient_id, MAX(encounter_datetime) AS data_ult_linhat
    FROM
        encounter e
    INNER JOIN obs o ON e.encounter_id = o.encounter_id
    WHERE
        e.encounter_type IN (6 , 9, 13)
            AND e.voided = 0
            AND o.voided = 0
            AND o.concept_id = 23951
            AND e.encounter_datetime <= :endDate
    GROUP BY patient_id) ult_linhat
    INNER JOIN encounter e ON e.patient_id = ult_linhat.patient_id
    INNER JOIN obs o ON o.encounter_id = e.encounter_id
    WHERE
        e.encounter_type IN (6 , 9, 53)
            AND ult_linhat.data_ult_linhat = e.encounter_datetime
            AND e.voided = 0
            AND o.voided = 0
            AND o.concept_id = 23951
    GROUP BY patient_id) tb_lam ON tb_lam.patient_id = inicio_real.patient_id
  /**  ****************	Ultimo Pedido de CV ba ficha clinica **************************** **/
       LEFT JOIN (
         select p.patient_id, max(e.encounter_datetime) data_pedido_cv
         from patient p
                  inner join encounter e on p.patient_id = e.patient_id
                  inner join obs pedido on pedido.encounter_id = e.encounter_id
         where p.voided = 0
           and e.voided = 0
           and pedido.voided = 0
           and pedido.concept_id = 23722
           and pedido.value_coded = 856
           and e.encounter_type in (6, 9)
           and e.location_id=:location
         group by p.patient_id) ult_ped_cv ON ult_ped_cv.patient_id =  inicio_real.patient_id
    /************************* Crag **********************************************/
    LEFT JOIN (SELECT
        e.patient_id,
            CASE o.value_coded
                WHEN 664 THEN 'NEGATIVO'
                WHEN 703 THEN 'POSITIVO'
                ELSE ''
            END AS resul_tb_crag,
            encounter_datetime AS data_result
    FROM
        (SELECT
        e.patient_id, MAX(encounter_datetime) AS data_crag
    FROM
        encounter e
    INNER JOIN obs o ON e.encounter_id = o.encounter_id
    WHERE
        e.encounter_type IN (6 , 9, 13)
            AND e.voided = 0
            AND o.voided = 0
            AND o.concept_id = 23952
            AND e.encounter_datetime <=:endDate
    GROUP BY patient_id) ult_crag
    INNER JOIN encounter e ON e.patient_id = ult_crag.patient_id
    INNER JOIN obs o ON o.encounter_id = e.encounter_id
    WHERE
        e.encounter_type IN (6 , 9, 53)
            AND ult_crag.data_crag = e.encounter_datetime
            AND e.voided = 0
            AND o.voided = 0
            AND o.concept_id = 23952
    GROUP BY patient_id) tb_crag ON tb_crag.patient_id = inicio_real.patient_id
    /************************** keypop concept_id = 23703 ****************************/
               LEFT JOIN
		(SELECT ultimavisita_keypop.patient_id,ultimavisita_keypop.encounter_datetime data_keypop,
        CASE o.value_coded
					WHEN '1377'  THEN 'HSH'
					WHEN '20454' THEN 'PID'
					WHEN '20426' THEN 'REC'
					WHEN '1901'  THEN 'MTS'
					WHEN '23885' THEN 'Outro'
				ELSE '' END AS populacaochave
			FROM

			(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime, e.encounter_type
				FROM 	encounter e
                        INNER JOIN obs o ON o.encounter_id =e.encounter_id
				       AND 	e.voided=0  AND o.voided=0   AND o.concept_id=23703 AND e.encounter_type IN (6,9,34,35)  AND e.location_id=:location
				GROUP BY e.patient_id
			) ultimavisita_keypop
			INNER JOIN encounter e ON e.patient_id=ultimavisita_keypop.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=23703 AND o.voided=0 AND e.encounter_datetime=ultimavisita_keypop.encounter_datetime AND
			e.encounter_type IN (6,9,34,35)  AND e.location_id=:location
			GROUP BY e.patient_id
		) keypop ON keypop.patient_id=inicio_real.patient_id
  /************************** Resultado da VIA-CCU  FC -  concept_id = 2094 ****************************/
               LEFT JOIN
		(
SELECT ultimavisita_rastreio_ccu.patient_id,ultimavisita_rastreio_ccu.encounter_datetime data_rastreio,
        CASE o.value_coded
                when 5622 then 'OUTRO, NAO CODIFICADO'
                when 664 then 'NEGATIVO'
                when 703 then 'POSITIVO'
                when 2093 then 'SUSPEITO DE CANCRO'

				ELSE '' END AS resultado_via
			FROM

			(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime, e.encounter_type
				FROM 	encounter e
                        INNER JOIN obs o ON o.encounter_id =e.encounter_id
				       AND 	e.voided=0  AND o.voided=0   AND o.concept_id=2094  AND e.encounter_type =6  AND e.location_id=:location
				GROUP BY e.patient_id
			) ultimavisita_rastreio_ccu
			INNER JOIN encounter e ON e.patient_id=ultimavisita_rastreio_ccu.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=2094 AND o.voided=0 AND e.encounter_datetime=ultimavisita_rastreio_ccu.encounter_datetime AND
			e.encounter_type=6 AND e.location_id=:location
			GROUP BY e.patient_id

		) rastreio_ccu_fc  ON rastreio_ccu_fc.patient_id=inicio_real.patient_id

		      /************************** Resultado da VIA Ficha CCU - concept_id = 2094 ****************************/
               LEFT JOIN
		(
SELECT ultimavisita_rastreio_ccu.patient_id,ultimavisita_rastreio_ccu.encounter_datetime data_rastreio,
        CASE o.value_coded
                when 5622 then 'OUTRO, NAO CODIFICADO'
                when 664 then 'NEGATIVO'
                when 703 then 'POSITIVO'
                when 2093 then 'SUSPEITO DE CANCRO'

				ELSE '' END AS resultado_via
			FROM

			(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime, e.encounter_type
				FROM 	encounter e
                        INNER JOIN obs o ON o.encounter_id =e.encounter_id
				       AND 	e.voided=0  AND o.voided=0   AND o.concept_id=2094  AND e.encounter_type = 28  AND e.location_id=:location
				GROUP BY e.patient_id
			) ultimavisita_rastreio_ccu
			INNER JOIN encounter e ON e.patient_id=ultimavisita_rastreio_ccu.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=2094 AND o.voided=0 AND e.encounter_datetime=ultimavisita_rastreio_ccu.encounter_datetime AND
			e.encounter_type =28  AND e.location_id=:location
			GROUP BY e.patient_id

		) rastreio_ccu_ficha_ccu ON rastreio_ccu_ficha_ccu.patient_id=inicio_real.patient_id

		      /************************** Resultado da HPV concept_id = 165436 ****************************/
               LEFT JOIN
		(
SELECT ultimavisita_rastreio_hpv.patient_id,ultimavisita_rastreio_hpv.encounter_datetime data_rastreio,
        CASE o.value_coded
                when 5622 then 'OUTRO, NAO CODIFICADO'
                when 664 then 'NEGATIVO'
                when 703 then 'POSITIVO'

				ELSE '' END AS resultado_hpv
			FROM

			(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime, e.encounter_type
				FROM 	encounter e
                        INNER JOIN obs o ON o.encounter_id =e.encounter_id
				       AND 	e.voided=0  AND o.voided=0   AND o.concept_id=165436  AND e.encounter_type IN (6,28)  AND e.location_id=:location
				GROUP BY e.patient_id
			) ultimavisita_rastreio_hpv
			INNER JOIN encounter e ON e.patient_id=ultimavisita_rastreio_hpv.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=165436 AND o.voided=0 AND e.encounter_datetime=ultimavisita_rastreio_hpv.encounter_datetime AND
			e.encounter_type IN (6,28)  AND e.location_id=:location
			GROUP BY e.patient_id

		) rastreio_hpv ON rastreio_hpv.patient_id=inicio_real.patient_id

	      /************  GAAC  *********************/
		/*LEFT JOIN
		(
			SELECT DISTINCT member_id FROM gaac_member WHERE voided=0
		) gaaac ON gaaac.member_id=inicio_real.patient_id */

        /************  Peso  *********************/
        LEFT JOIN
		(SELECT ultimavisita.patient_id,ultimavisita.encounter_datetime,o.value_numeric peso
			FROM

			(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime
				FROM 	encounter e
                        INNER JOIN obs o ON o.encounter_id =e.encounter_id
				       AND 	e.voided=0 AND o.voided=0   AND o.concept_id=5089 AND e.encounter_type IN (6,9) AND e.location_id=:location
				GROUP BY e.patient_id
			) ultimavisita
			INNER JOIN encounter e ON e.patient_id=ultimavisita.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=5089 AND o.voided=0 AND e.encounter_datetime=ultimavisita.encounter_datetime AND
			e.encounter_type IN (6,9) AND e.location_id=:location
		) weight ON weight.patient_id=inicio_real.patient_id

   /****************************************  Altura  *****************************************************/
		 LEFT JOIN
		(SELECT ultimavisita_peso.patient_id,ultimavisita_peso.encounter_datetime,o.value_numeric AS altura
			FROM

			(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime
				FROM 	encounter e
                        INNER JOIN obs o ON o.encounter_id =e.encounter_id
				WHERE 	e.voided=0 AND o.voided=0   AND o.concept_id=5090 AND e.encounter_type IN (6,9) AND e.location_id=:location
				GROUP BY e.patient_id
			) ultimavisita_peso
			INNER JOIN encounter e ON e.patient_id=ultimavisita_peso.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=5090 AND o.voided=0 AND e.encounter_datetime=ultimavisita_peso.encounter_datetime AND
			e.encounter_type IN (6,9) AND e.location_id=:location
		) height ON height.patient_id=inicio_real.patient_id

   /****************************************  Hemoglobina  **************************************************/
		LEFT JOIN
		(SELECT ultimavisita_hemoglobina.patient_id,ultimavisita_hemoglobina.encounter_datetime,o.value_numeric hemoglobina
			FROM

			(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime
				FROM 	encounter e
	                        INNER JOIN obs o ON o.encounter_id =e.encounter_id
				WHERE 	e.voided=0 AND o.voided=0   AND o.concept_id=1692 AND e.encounter_type IN (6,9) AND e.location_id=:location
				GROUP BY e.patient_id
			) ultimavisita_hemoglobina
			INNER JOIN encounter e ON e.patient_id=ultimavisita_hemoglobina.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=1692 AND o.voided=0 AND e.encounter_datetime=ultimavisita_hemoglobina.encounter_datetime AND
			e.encounter_type IN (6,9) AND e.location_id=:location
		) hemog ON hemog.patient_id=inicio_real.patient_id

   /*****************************   gravida nos ultimos 12 meses   *************************************************/
   LEFT JOIN
	(	/*SELECT patient_id, data_gravida
		FROM
			( SELECT p.patient_id,MAX(obs_datetime) data_gravida
			FROM 	patient p
					INNER JOIN encounter e ON p.patient_id=e.patient_id
					INNER JOIN obs o ON e.encounter_id=o.encounter_id
			WHERE 	p.voided=0 AND e.voided=0 AND o.voided=0 AND concept_id = 1982 AND value_coded = 1065
					AND e.encounter_type =6 AND o.obs_datetime BETWEEN DATE_SUB(:endDate, INTERVAL 12 MONTH) AND  :endDate  AND
					e.location_id=:location
			GROUP BY p.patient_id
			) gravida
  */
			select pp.patient_id,pp.date_enrolled as data_gravida
			from 	patient_program pp
			where 	pp.program_id in (3,8) and pp.voided=0 and  pp.date_completed is null and
					pp.date_enrolled between  :startDate and  :endDate  and pp.location_id=:location
		group by patient_id
	) gravida_real ON gravida_real.patient_id=inicio_real.patient_id

  /*******************************              LACTANTES              *********************************************/
     LEFT JOIN  (	SELECT patient_id,  date_enrolled
		FROM
			(SELECT p.patient_id,MAX(obs_datetime) date_enrolled
			FROM 	patient p
					INNER JOIN encounter e ON p.patient_id=e.patient_id
					INNER JOIN obs o ON e.encounter_id=o.encounter_id
			WHERE 	p.voided=0 AND e.voided=0 AND o.voided=0 AND concept_id = 6332 AND value_coded = 1065
					AND e.encounter_type =6 AND o.obs_datetime BETWEEN DATE_SUB(:endDate, INTERVAL 18 MONTH) AND :endDate  AND
					e.location_id=:location
			GROUP BY p.patient_id

			) lactante

	) lactante_real ON lactante_real.patient_id=inicio_real.patient_id

 		/************************** Modelos  o.concept_id in (23724,23725,23726,23727,23729,23730,23731,23732,23888) ****************************/
		LEFT JOIN
		(

select modelos_estado.patient_id, modelos_estado.modelodf, modelos_estado.data_modelo, modelos_estado.status, modelos_estado.data_status,
         modelos_estado.value_coded
from (
select mds.patient_id ,
       mds.modelodf,
       mds.data_modelo as data_modelo,
       st.status,
       st.data_status,
       st.value_coded,
       mds.obs_group_id
from (
                SELECT 	e.patient_id ,
				CASE o.value_coded
 WHEN  165314 THEN 'DISPENSA ANUAL DE ARV'
 WHEN  165179 THEN 'DISPENSA COMUNITARIA;RIA VIA APE'
 WHEN  165265 THEN 'CLINICAS MVEIS (DCCM)'
 WHEN  165264 THEN 'BRIGADAS MVEIS (DCBM)'
 WHEN  23729 THEN 'FLUXO RÁPIDO (FR)'
 WHEN  165321 THEN 'DOENCA AVANCADA POR HIV'
 WHEN  23731 THEN 'DISPENSA COMUNITÁRIA (DC)'
 WHEN  23888 THEN 'DISPENSA SEMESTRAL'
 WHEN  23726 THEN 'CLUBES DE ADESÃO (CA)'
 WHEN  165340 THEN 'DISPENSA BIMESTRAL'
 WHEN  23732 THEN 'OUTRO MODELO'
 WHEN  165178 THEN 'DISPENSA COMUNITÁRIA VIA PROVEDOR'
 WHEN  165319 THEN 'PARAGEM UNICA NO SAAJ'
 WHEN  165318 THEN 'PARAGEM UNICA NOS SERVICOS DE TARV'
 WHEN  23730 THEN 'DISPENSA TRIMESTRAL (DT)'
 WHEN  165315 THEN 'DISPENSA DESCENTRALIZADA DE ARV'
 WHEN  165316 THEN 'EXTENSAO DE HORARIO'
 WHEN  23725 THEN 'ABORDAGEM FAMILIAR (AF)'
 WHEN  165177 THEN 'FARMAC/FARMÁCIA PRIVADA'
 WHEN  165317 THEN 'PARAGEM UNICA NO SECTOR DA TB'
 WHEN  23727 THEN 'PARAGEM ÚNICA (PU)'
 WHEN  23724 THEN 'Gaac (GA)'
 WHEN  165320 THEN 'PARAGEM UNICA NA SMI'

 	ELSE '' END AS modelodf,

				max(encounter_datetime) as data_modelo,
                                 o.obs_group_id
			FROM 	obs o
			INNER JOIN encounter e ON e.encounter_id=o.encounter_id
			WHERE 	e.encounter_type IN (6,9) AND e.voided=0 AND o.voided=0 AND o.concept_id in (165174)
			 AND o.location_id=:location   and o.value_coded in (165179,165177,165178,23731,165264,165179,165315)
			            group by patient_id, modelodf, o.obs_group_id
        ) mds

                left join

(
                SELECT 	e.patient_id ,
                         o.value_coded,
				CASE o.value_coded
                WHEN 1256 THEN 'CASO NOVO'
                WHEN 1257 THEN 'MANTER'
                WHEN 1267 THEN 'COMPLETO'
                ELSE o.value_coded end AS status,
                max(encounter_datetime) as data_status,
                 o.obs_group_id as obs_group_id

			FROM 	obs o
			INNER JOIN encounter e ON e.encounter_id=o.encounter_id
			WHERE 	e.encounter_type IN (6,9) AND e.voided=0 AND o.voided=0 AND o.concept_id in (165322)
			 AND o.location_id=:location
            group by patient_id , status, o.obs_group_id

                     ) st  on st.obs_group_id = mds.obs_group_id group by mds.patient_id, mds.modelodf, mds.data_modelo) modelos_estado

		) modelodf ON modelodf.patient_id=inicio_real.patient_id

	/** **************************************** Tipo dispensa  concept_id = 23739 **************************************** **/
    LEFT JOIN
		( SELECT 	e.patient_id,
				CASE o.value_coded
					WHEN 23888  THEN 'DISPENSA SEMESTRAL'
					WHEN 1098 THEN   'DISPENSA MENSAL'
					WHEN 23720 THEN  'DISPENSA TRIMESTRAL'
				    when 165314 THEN   'DISPENSA ANUAL'
				   WHEN 165340 THEN   'DISPENSA BIMESTRAL'
				ELSE '' END AS tipodispensa,
                e.encounter_datetime
                FROM encounter e INNER JOIN
                ( SELECT e.patient_id, MAX(encounter_datetime) AS data_ult_tipo_dis
					FROM 	obs o
					INNER JOIN encounter e ON o.encounter_id=e.encounter_id
					WHERE 	e.encounter_type IN (6,9,53) AND e.voided=0 AND o.voided=0 AND o.concept_id = 23739 AND o.location_id=:location
					GROUP BY patient_id ) ult_dispensa
					ON e.patient_id =ult_dispensa.patient_id
            INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE 	e.encounter_type IN (6,9,53)
             AND ult_dispensa.data_ult_tipo_dis = e.encounter_datetime
             AND o.voided=0 AND o.concept_id = 23739
             GROUP BY patient_id
		) tipo_dispensa ON tipo_dispensa.patient_id=inicio_real.patient_id

    /* ]   *********************************** Estado de Permanencia TARV-Reinicio  **********************************************/
    LEFT JOIN (SELECT
        e.patient_id,
        IF(o.value_coded = 1705, 'REINICIO', '') AS estado_permanencia,
            encounter_datetime                   AS data_consulta
    FROM
        (SELECT
        e.patient_id, MAX(encounter_datetime) AS data_ult_linhat
    FROM
        encounter e
    INNER JOIN obs o ON e.encounter_id = o.encounter_id
    WHERE
        e.encounter_type IN (6 , 9)
            AND e.voided = 0
            AND o.voided = 0
            AND o.concept_id = 6273
            AND e.encounter_datetime BETWEEN date_sub(:endDate, interval 1 YEAR) AND :endDate
    GROUP BY patient_id) ult_linhat
    INNER JOIN encounter e ON e.patient_id = ult_linhat.patient_id
    INNER JOIN obs o ON o.encounter_id = e.encounter_id
    WHERE
        e.encounter_type IN (6 , 9)
            AND ult_linhat.data_ult_linhat = e.encounter_datetime
            AND e.voided = 0
            AND o.voided = 0
            AND o.concept_id = 6273
    GROUP BY patient_id) permanencia ON permanencia.patient_id = inicio_real.patient_id

/* A penultima CV deve vir de um dia anterior ao da ultima. */
LEFT JOIN obs cv_ultima ON cv_ultima.obs_id = (
    SELECT o.obs_id
    FROM encounter e
    INNER JOIN obs o ON o.encounter_id = e.encounter_id
    WHERE e.patient_id = inicio_real.patient_id
      AND e.location_id = :location
      AND e.encounter_type IN (6, 9)
      AND e.voided = 0 AND o.voided = 0
      AND e.encounter_datetime < DATE_ADD(:endDate, INTERVAL 1 DAY)
      AND ((o.concept_id = 856 AND o.value_numeric IS NOT NULL)
           OR (o.concept_id = 1305 AND o.value_coded IS NOT NULL))
    ORDER BY e.encounter_datetime DESC, (o.concept_id = 856) DESC, o.value_numeric DESC, o.obs_id DESC
    LIMIT 1
)
LEFT JOIN encounter e_cv_ultima ON e_cv_ultima.encounter_id = cv_ultima.encounter_id
LEFT JOIN obs cv_penultima ON cv_penultima.obs_id = (
    SELECT o.obs_id
    FROM encounter e
    INNER JOIN obs o ON o.encounter_id = e.encounter_id
    WHERE e.patient_id = inicio_real.patient_id
      AND e.location_id = :location
      AND e.encounter_type IN (6, 9)
      AND e.voided = 0 AND o.voided = 0
      AND e.encounter_datetime < DATE(e_cv_ultima.encounter_datetime)
      AND ((o.concept_id = 856 AND o.value_numeric IS NOT NULL)
           OR (o.concept_id = 1305 AND o.value_coded IS NOT NULL))
    ORDER BY e.encounter_datetime DESC, (o.concept_id = 856) DESC, o.value_numeric DESC, o.obs_id DESC
    LIMIT 1
)
LEFT JOIN encounter e_cv_penultima ON e_cv_penultima.encounter_id = cv_penultima.encounter_id

        /** ************************** LinhaTerapeutica concept_id = 21151  * ********************************************** **/
        LEFT JOIN
		(
SELECT 	e.patient_id,
				CASE o.value_coded
					WHEN 21148  THEN 'SEGUNDA LINHA'
					WHEN 21149  THEN 'TERCEIRA LINHA'
					WHEN 21150  THEN 'PRIMEIRA LINHA'
				ELSE '' END AS linhat,
                encounter_datetime AS data_ult_linha
				FROM 	(
							SELECT 	e.patient_id,MAX(encounter_datetime) AS data_ult_linhat
							FROM encounter e INNER JOIN obs o ON e.encounter_id=o.encounter_id
							WHERE e.encounter_type IN (6,9,53) AND e.voided=0 AND o.voided=0 AND o.concept_id = 21151
							GROUP BY patient_id
				) ult_linhat
			INNER JOIN encounter e ON e.patient_id=ult_linhat.patient_id
            INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE 	e.encounter_type IN (6,9,53) AND ult_linhat.data_ult_linhat =e.encounter_datetime AND e.voided=0 AND o.voided=0 AND o.concept_id = 21151
            GROUP BY patient_id
		) linha_terapeutica ON linha_terapeutica.patient_id=inicio_real.patient_id


/* Ultimo CD4 da Ficha Clinica, Ficha de Laboratorio, e-Lab ou Ficha DAH. */
LEFT JOIN obs cd4_obs ON cd4_obs.obs_id = (
    SELECT o.obs_id
    FROM encounter e
    INNER JOIN obs o ON o.encounter_id = e.encounter_id
    WHERE e.patient_id = inicio_real.patient_id
      AND e.location_id = :location
      AND e.encounter_type IN (6, 9, 13, 51, 90)
      AND e.voided = 0 AND o.voided = 0
      AND e.encounter_datetime < DATE_ADD(:endDate, INTERVAL 1 DAY)
      AND ((o.concept_id IN (1695, 730) AND o.value_numeric IS NOT NULL)
           OR (e.encounter_type = 13 AND o.concept_id = 5497 AND o.value_numeric IS NOT NULL)
           OR (o.concept_id = 165515 AND o.value_coded IN (165513, 1254)))
    ORDER BY e.encounter_datetime DESC,
             CASE o.concept_id WHEN 730 THEN 2 WHEN 165515 THEN 3 ELSE 1 END,
             o.obs_id DESC
    LIMIT 1
)
LEFT JOIN encounter e_cd4_obs ON e_cd4_obs.encounter_id = cd4_obs.encounter_id
       	/**  ******************************************  Levantamento de ARV Master Card  **** ************************************ **/
            LEFT JOIN (
	SELECT ult_lev_master_card.patient_id,o.value_datetime AS data_ult_lev_master_card
		FROM

			(	SELECT 	e.patient_id,MAX(o.value_datetime) AS value_datetime
				FROM 	encounter e INNER JOIN obs o ON e.encounter_id=o.encounter_id
				WHERE 	e.voided=0 AND o.voided=0 AND e.encounter_type =52 AND o.concept_id=23866
				GROUP BY patient_id
			) ult_lev_master_card
			INNER JOIN encounter e ON e.patient_id=ult_lev_master_card.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=23866 AND o.voided=0 AND e.voided=0 AND o.value_datetime=ult_lev_master_card.value_datetime AND
			e.encounter_type =52
           GROUP BY patient_id
            ) ult_levant_master_card ON ult_levant_master_card.patient_id = inicio_real.patient_id
	    /* ************ ******************************  Ultima mestruacao    ******************** ******************************/
		LEFT JOIN
		(SELECT ultimavisita_mentruacao.patient_id,ultimavisita_mentruacao.encounter_datetime,o.value_datetime
			FROM

			(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime
				FROM 	encounter e
                        INNER JOIN obs o ON o.encounter_id =e.encounter_id
				WHERE 	e.voided=0  AND o.voided=0   AND o.concept_id=1465 AND e.encounter_type IN (6,9) AND e.location_id=:location
				GROUP BY e.patient_id
			) ultimavisita_mentruacao
			INNER JOIN encounter e ON e.patient_id=ultimavisita_mentruacao.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=1465 AND o.voided=0 AND e.encounter_datetime=ultimavisita_mentruacao.encounter_datetime AND
			e.encounter_type IN (6,9) AND e.location_id=:location
		) ult_mestr ON ult_mestr.patient_id=inicio_real.patient_id


          /***********************   Factores de risco de adesao *****************************************************/
          LEFT JOIN (SELECT
						e.patient_id,
						o.value_coded,
						CASE  o.value_coded
						WHEN 6436  THEN   'Estigma/Preocupado com a privacidade'
						WHEN 23769 THEN  'ASPECTOS CULTURAIS OU TRADICIONAIS (P)'
						WHEN 23768 THEN  'PERDEU / ESQUECEU / PARTILHOU COMPRIMIDOS (L)'
						WHEN 6303  THEN   'VIOLENCIA BASEADA NO GENERO'
						WHEN 23767 THEN 'SENTE-SE MELHOR (E)'
						WHEN 18698 THEN  'FALTA DE ALIMENTO'
						WHEN 207   THEN 'DEPRESSÃO'
						WHEN 820   THEN 'PROBLEMAS DE TRANSPORTE'
						WHEN 1936  THEN 'UTENTE SETENTE-SE DOENTE'
						WHEN 1956  THEN 'NÃO ACREDITO NO REULTADO'
						WHEN 2015  THEN 'EFEITOS SECUNDARIOS ARV'
						WHEN 2153  THEN  'FALTA DE APOIO'
						WHEN 2155  THEN 'NÃO REVELOU SEU DIAGNOSTICO'
						WHEN 6186  THEN 'NAO ACREDITA NO TRATAMENTO'
						WHEN 23766 THEN 'SÃO MUITOS COMPRIMIDOS (D)'
						WHEN 2017  THEN 'OUTRO MOTIVO DE FALTA'
						WHEN 1603  THEN  'ABUSO DE ALCOOL'
						END AS factor_risco,
                        ult_risco_adesao.data_ult_risco_adesao
						FROM encounter e INNER JOIN
										(   SELECT e.patient_id, MAX(encounter_datetime) AS data_ult_risco_adesao
											FROM 	obs o
											INNER JOIN encounter e ON o.encounter_id=e.encounter_id
											WHERE 	e.encounter_type IN (6,9,18,35) AND e.voided=0 AND o.voided=0 AND o.concept_id = 6193 AND o.location_id=:location
											GROUP BY patient_id ) ult_risco_adesao
						ON ult_risco_adesao.patient_id=e.patient_id
						INNER JOIN obs o ON o.encounter_id=e.encounter_id
						WHERE e.encounter_datetime = ult_risco_adesao.data_ult_risco_adesao AND
						e.voided=0 AND o.voided=0 AND o.concept_id = 6193 AND o.location_id=:location
						AND e.encounter_type IN (6,9,18,35)
						GROUP BY patient_id ) risco_adesao ON risco_adesao.patient_id =  inicio_real.patient_id AND DATEDIFF(:endDate,risco_adesao.data_ult_risco_adesao)/30 <= 3

		 /*******************************   Patients enrolled in PTV/ETV Program: OpenMRS Program ************************************/
        LEFT JOIN (

						/*Patients enrolled in PTV/ETV Program: OpenMRS Program*/
						SELECT 	pg.patient_id,date_enrolled
						FROM 	patient p INNER JOIN patient_program pg ON p.patient_id=pg.patient_id
						WHERE 	pg.voided=0 AND p.voided=0 AND program_id=8 AND  date_enrolled  BETWEEN DATE_SUB(:endDate , INTERVAL 9 MONTH ) AND :endDate
						GROUP BY pg.patient_id
        ) ptv ON ptv.patient_id= inicio_real.patient_id


 /*****************************   ultimo levantamento ************** **********************
		LEFT JOIN
		(

	SELECT visita2.patient_id ,
(	SELECT	 visita.encounter_datetime
					FROM
                    ( SELECT p.patient_id,  e.encounter_datetime FROM  encounter e
							INNER JOIN patient p ON p.patient_id=e.patient_id
					WHERE 	e.voided=0 AND p.voided=0 AND e.encounter_type IN (18) AND e.form_id =130
						and e.voided=0	AND e.encounter_datetime<=:endDate
						) visita
    WHERE visita.patient_id = visita2.patient_id
    ORDER BY encounter_datetime  DESC
    LIMIT 0,1
) AS encounter_datetime
FROM 	   ( SELECT p.patient_id, e.encounter_datetime FROM  encounter e
							INNER JOIN patient p ON p.patient_id=e.patient_id
					WHERE 	e.voided=0 AND p.voided=0 AND e.encounter_type IN (18) AND e.form_id =130
						and e.voided=0	AND e.encounter_datetime<=:endDate
				) visita2
GROUP BY visita2.patient_id

		) ult_fila ON ult_fila.patient_id = inicio_real.patient_id
   */
  /*  ************************************   penultimo  levantamento ***** *******************************
		LEFT JOIN
		(

		SELECT visita2.patient_id ,
(	SELECT	 visita.encounter_datetime
					FROM
                    ( SELECT p.patient_id,  e.encounter_datetime FROM  encounter e
							INNER JOIN patient p ON p.patient_id=e.patient_id
					WHERE 	e.voided=0 AND p.voided=0 AND e.encounter_type IN (18) AND e.form_id =130
							AND e.encounter_datetime<=:endDate
						) visita
    WHERE visita.patient_id = visita2.patient_id
    ORDER BY encounter_datetime  DESC
    LIMIT 1,1
) AS encounter_datetime
FROM 	   ( SELECT p.patient_id, e.encounter_datetime FROM  encounter e
							INNER JOIN patient p ON p.patient_id=e.patient_id
					WHERE 	e.voided=0 AND p.voided=0 AND e.encounter_type IN (18) AND e.form_id =130
							AND e.encounter_datetime<=:endDate
				) visita2
GROUP BY visita2.patient_id

		) 2_ult_fila ON 2_ult_fila.patient_id = inicio_real.patient_id

  /* ********* ********************************   3 ultimo  levantamento ******* *****************************
		LEFT JOIN
		(
		SELECT visita2.patient_id ,
(	SELECT	 visita.encounter_datetime
					FROM
                    ( SELECT p.patient_id,  e.encounter_datetime FROM  encounter e
							INNER JOIN patient p ON p.patient_id=e.patient_id
					WHERE 	e.voided=0 AND p.voided=0 AND e.encounter_type IN (18) AND e.form_id =130
							AND e.encounter_datetime<=:endDate
						) visita
    WHERE visita.patient_id = visita2.patient_id
    ORDER BY encounter_datetime  DESC
    LIMIT 2,1
) AS encounter_datetime
FROM 	   ( SELECT p.patient_id, e.encounter_datetime FROM  encounter e
							INNER JOIN patient p ON p.patient_id=e.patient_id
					WHERE 	e.voided=0 AND p.voided=0 AND e.encounter_type IN (18) AND e.form_id =130
							AND e.encounter_datetime<=:endDate
				) visita2
GROUP BY visita2.patient_id

		) 3_ult_fila ON 3_ult_fila.patient_id = inicio_real.patient_id
****************************************************************************************************************** */
	/*  ** ******************************************  ultima visita  **** ************************************* */
		LEFT JOIN (


SELECT visita2.patient_id ,
(	SELECT	 visita.encounter_datetime
					FROM
                    ( SELECT p.patient_id,  e.encounter_datetime FROM  encounter e
							INNER JOIN patient p ON p.patient_id=e.patient_id
					WHERE 	e.voided=0 AND p.voided=0 AND e.encounter_type IN (6,9)
							AND e.encounter_datetime<=:endDate
						) visita
    WHERE visita.patient_id = visita2.patient_id
    ORDER BY encounter_datetime  DESC
    LIMIT 0,1
) AS encounter_datetime
FROM 	   ( SELECT p.patient_id, e.encounter_datetime FROM  encounter e
							INNER JOIN patient p ON p.patient_id=e.patient_id
					WHERE 	e.voided=0 AND p.voided=0 AND e.encounter_type IN (6,9)
							AND e.encounter_datetime<=:endDate
				) visita2
GROUP BY visita2.patient_id
		) ult_vis ON ult_vis.patient_id = inicio_real.patient_id

LEFT JOIN (
	SELECT ultimavisita.patient_id,ultimavisita.encounter_datetime,o.value_datetime,e.location_id,e.encounter_id
		FROM

			(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime
				FROM 	encounter e inner join patient p on p.patient_id=e.patient_id
				WHERE 	p.voided=0 and e.voided=0 AND e.encounter_type IN (9,6)
				GROUP BY e.patient_id
			) ultimavisita
			INNER JOIN encounter e ON e.patient_id=ultimavisita.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=1410 AND o.voided=0 AND e.voided=0 AND e.encounter_datetime=ultimavisita.encounter_datetime AND
			e.encounter_type IN (9,6) AND e.location_id=:location
			 GROUP BY e.patient_id
            ) ult_seguimento ON ult_seguimento.patient_id = inicio_real.patient_id

	 /* *******************************************  Ultimo APSS  *** ************************************** */

LEFT JOIN (
		SELECT ultimavisita.patient_id,ultimavisita.encounter_datetime,o.value_datetime,e.location_id,e.encounter_id
			FROM

				(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime
					FROM 	encounter e
					inner join patient p on p.patient_id=e.patient_id
					inner join obs o on o.encounter_id=e.encounter_id
					WHERE 	p.voided=0 and e.voided=0 and o.voided=0
					AND o.concept_id=6310
					AND e.encounter_type IN (34,35)
					AND e.location_id=:location
					AND e.encounter_datetime<=:endDate
					GROUP BY e.patient_id
				) ultimavisita
				INNER JOIN encounter e ON e.patient_id=ultimavisita.patient_id
				INNER JOIN obs o ON o.encounter_id=e.encounter_id
				WHERE o.concept_id=6310 AND o.voided=0 AND e.voided=0 AND e.encounter_datetime=ultimavisita.encounter_datetime AND
				e.encounter_type IN (34,35) AND e.location_id=:location
				 GROUP BY e.patient_id
	            ) ult_apss ON ult_apss.patient_id = inicio_real.patient_id


	/*   ********************************************  3 ultima  visita  *** ***************************************
		LEFT JOIN (


SELECT visita2.patient_id ,
(	SELECT	 visita.encounter_datetime
					FROM
                    ( SELECT p.patient_id,  e.encounter_datetime FROM  encounter e
							INNER JOIN patient p ON p.patient_id=e.patient_id
					WHERE 	e.voided=0 AND p.voided=0 AND e.encounter_type IN (6,9)
							AND e.encounter_datetime<=:endDate
						) visita
    WHERE visita.patient_id = visita2.patient_id
    ORDER BY encounter_datetime  DESC
    LIMIT 2,1
) AS encounter_datetime
FROM 	   ( SELECT p.patient_id, e.encounter_datetime FROM  encounter e
							INNER JOIN patient p ON p.patient_id=e.patient_id
					WHERE 	e.voided=0 AND p.voided=0 AND e.encounter_type IN (6,9)
							AND e.encounter_datetime<=:endDate
				) visita2
GROUP BY visita2.patient_id
		) 3_ult_vis ON 3_ult_vis.patient_id = inicio_real.patient_id
       */
	/* * **************************** Escolaridade **** ********************************************** */
		LEFT JOIN
		(SELECT ultimavisita_escolaridade.patient_id,
		CASE o.value_coded
                WHEN 1445  THEN  'NENHUMA EDUCAÇÃO FORMAL'
                WHEN 1446 THEN  'PRIMARIO'
               WHEN 1447 THEN  'SECONDÁRIO, NIVEL BASICO'
              WHEN 1448 THEN  ' UNIVERSITARIO'
               WHEN 6124 THEN  'TÉCNICO BÁSICO'
                WHEN 1444 THEN  'TÉCNICO MÉDIO'
               ELSE 'OUTRO'
           END  AS nivel_escolaridade,
		   ultimavisita_escolaridade.encounter_datetime AS data_ult_esc
			FROM

			(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime
				FROM 	encounter e
                        INNER JOIN obs o ON o.encounter_id =e.encounter_id
				WHERE 	e.voided=0  AND o.voided=0   AND o.concept_id=1443 AND e.encounter_type =53 AND e.location_id=:location
				GROUP BY e.patient_id
			) ultimavisita_escolaridade
			INNER JOIN encounter e ON e.patient_id=ultimavisita_escolaridade.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=1443 AND o.voided=0 AND e.encounter_datetime=ultimavisita_escolaridade.encounter_datetime AND
			e.encounter_type =53 AND e.location_id=:location
		) escola ON escola.patient_id=inicio_real.patient_id
        /** **************************** ITS concept_id=174 ********************************************** */

left join (

SELECT 	e.patient_id,
				CASE o.value_coded
				  when	12611 then 'Transtorno inflamatório do escroto'
                  when  6747  then   'Granuloma inguinal'
                  when  223   then   'SIFILIS'
                  when  864   then   'ULCERAS GENETAIS'
                  when  902   then   'DOENCA INFLAMATORIA PELVICA'
                  when  5993  then   'LEUCORREIAS'
                  when  5993  then   'CORRIMENTO'
                  when  5995  then   'CORRIMENTO URETRAL'
                  when  5995  then   'Secreção uretra'
				ELSE '' END AS its,
                e.encounter_datetime
                FROM encounter e INNER JOIN
                ( SELECT e.patient_id, MAX(encounter_datetime) AS data_ult_tipo_dis
					FROM 	obs o
					INNER JOIN encounter e ON o.encounter_id=e.encounter_id
					WHERE 	e.encounter_type IN (6,9) AND e.voided=0 AND o.voided=0 AND o.concept_id = 174 AND o.location_id=:location
					GROUP BY patient_id ) ult_its
					ON e.patient_id =ult_its.patient_id
            INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE 	e.encounter_type IN (6,9)
             AND ult_its.data_ult_tipo_dis = e.encounter_datetime
             AND o.voided=0 AND o.concept_id = 174 AND o.location_id=:location
             GROUP BY patient_id
) its on its.patient_id = inicio_real.patient_id
                /** ************************** Profilaxia CTZ  6121 ********************************************** **/

        LEFT JOIN
		(
                SELECT e.patient_id,
                ficha_seguimento.data_ult_seguimento,
				CASE o.value_coded
				WHEN 1256 THEN 'NOVO'
				WHEN 1257 THEN 'CONTINUA'
				WHEN 1267 THEN 'TERMINA'
                WHEN 1065 THEN 'SIM'
                WHEN 1066 THEN 'NAO'
			    ELSE '' END AS estado
				FROM (
							SELECT 	e.patient_id,MAX(encounter_datetime) AS data_ult_seguimento
							FROM encounter e INNER JOIN obs o ON e.encounter_id=o.encounter_id
							WHERE e.encounter_type IN (6,9) AND e.voided=0 AND o.voided=0 AND o.concept_id = 6121 AND e.form_id=163
                            AND e.location_id=:location
							GROUP BY patient_id
				      )  ficha_seguimento

			INNER JOIN encounter e ON e.patient_id=ficha_seguimento.patient_id
            INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE 	e.encounter_type IN (6,9) AND ficha_seguimento.data_ult_seguimento =e.encounter_datetime AND e.voided=0 AND o.voided=0 AND o.concept_id = 6121
                     AND e.location_id=:location
            GROUP BY patient_id
		) profilaxia_ctz ON profilaxia_ctz.patient_id=inicio_real.patient_id

/* ******************************* Grupo de Apoio **************************** */
	Left join (
                SELECT e.patient_id,
                ficha_seguimento.data_ult_seguimento,
				CASE  o.value_coded
				    when 1256 then 'INICIA'
				    when 1257 then 'CONTINUA'
                    when 1267 then 'TERMINA'
                    ELSE '' END AS estado,
                CASE o.concept_id
                 when 23757 then  'ADOLESCENTES REVELADAS/OS AR'
                 when 23757 then  'ADOLESCENTES REVELADAS/OS AR'
				 when 165324 then 'ADOLESCENTE E JOVEM MENTOR'
                when 23753 then 'CRIANCAS REVELADAS CR'
                when 23755 then 'PAIS E CUIDADORES PC'
                when 24031 then 'Mãe Mentora'
                when 23759 then 'MAE PARA MAE MPM'
                when 165325 then 'HOMEM CAMPEAO'
                when 23772 then 'OUTRO GRUPO DE APOIO'
                ELSE  o.concept_id END AS grupo_apoio
				FROM (
							SELECT 	e.patient_id,MAX(encounter_datetime) AS data_ult_seguimento
							FROM encounter e INNER JOIN obs o ON e.encounter_id=o.encounter_id
							WHERE e.encounter_type IN (6,9,34,35) AND e.voided=0 AND o.voided=0 AND o.concept_id  in ( 23757, 165324, 23753, 23755, 24031, 23759, 165325, 23772)
							  AND e.location_id=:location
							GROUP BY patient_id
				      )  ficha_seguimento

			INNER JOIN encounter e ON e.patient_id=ficha_seguimento.patient_id
            INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE 	e.encounter_type IN (6,9,34,35) AND ficha_seguimento.data_ult_seguimento =e.encounter_datetime AND e.voided=0 AND
			       o.voided=0 AND o.concept_id in ( 23757, 165324, 23753, 23755, 24031, 23759, 165325, 23772)
                     AND e.location_id=:location
            GROUP BY patient_id ) g_apoio ON g_apoio.patient_id=inicio_real.patient_id



/* ******************************* Revelacao do diagnostico **************************** */
	 LEFT JOIN
		(SELECT ultimavisita_revelacao.patient_id,ultimavisita_revelacao.encounter_datetime,
        CASE o.value_coded
        WHEN 6338 THEN 'REVELADO PARCIALMENTE'
        WHEN 6337 THEN 'REVELADO'
        WHEN 6339 THEN 'NÃO REVELADO' END AS estado
			FROM

			(	SELECT 	e.patient_id,MAX(encounter_datetime) AS encounter_datetime, e.encounter_type
				FROM 	encounter e
                        INNER JOIN obs o ON o.encounter_id =e.encounter_id
				WHERE 	e.voided=0  AND o.voided=0   AND o.concept_id=6340  AND e.encounter_type IN (34,35) AND e.location_id=:location
				GROUP BY e.patient_id
			) ultimavisita_revelacao
			INNER JOIN encounter e ON e.patient_id=ultimavisita_revelacao.patient_id
			INNER JOIN obs o ON o.encounter_id=e.encounter_id
			WHERE o.concept_id=6340 AND o.voided=0 AND e.encounter_datetime=ultimavisita_revelacao.encounter_datetime AND
			e.encounter_type IN (34,35) AND e.location_id=:location
		) revelacao ON revelacao.patient_id=inicio_real.patient_id


        /************************** TRATAMENTO DE TUBERCULOSE NA FICHA CLINICA  ****************************/
               left join
		( Select ultimavisita_tb.patient_id, ultimavisita_tb.encounter_datetime data_marcado_tb,
        CASE o.value_coded
					WHEN '1256'  THEN 'INICIO'
					WHEN '1257' THEN 'CONTINUA'
				    WHEN '1267' THEN 'COMPLETO'
				ELSE 'OUTRO' END AS tratamento_tb
			from

			(	select 	e.patient_id,max(encounter_datetime) as encounter_datetime
				from 	encounter e
                        inner join obs o on o.encounter_id =e.encounter_id
				       and 	e.voided=0  and o.voided=0   and o.concept_id=1268 and e.encounter_type IN (6,9)  and e.location_id=:location
				group by e.patient_id
			) ultimavisita_tb
			inner join encounter e on e.patient_id=ultimavisita_tb.patient_id
			inner join obs o on o.encounter_id=e.encounter_id
			where o.concept_id=1268 and o.voided=0 and e.encounter_datetime=ultimavisita_tb.encounter_datetime and
			e.encounter_type in (6,9) and o.value_coded in (1256,1257) and e.location_id=:location
		) marcado_tb on marcado_tb.patient_id =   inicio_real.patient_id


/* ***************************************       Telefone    ******************************************************************* */
	LEFT JOIN (
		SELECT  p.person_id, p.value
		FROM person_attribute p
     WHERE  p.person_attribute_type_id=9
    AND p.value IS NOT NULL AND p.value<>'' AND p.voided=0
	) telef  ON telef.person_id = inicio_real.patient_id

/* ********************************* Consentimento **********************************/

   LEFT JOIN (
		SELECT ultapss.patient_id,ultapss.encounter_datetime,CASE o.value_coded WHEN 1065 THEN 'Sim' WHEN 1066 THEN 'Nao' END AS consentimento
					FROM

					(	SELECT 	p.patient_id,MAX(encounter_datetime) AS encounter_datetime
						FROM 	encounter e
								INNER JOIN patient p ON p.patient_id=e.patient_id
						WHERE 	e.voided=0 AND p.voided=0 AND e.encounter_type=35 AND e.location_id=:location
                        AND 	e.encounter_datetime<=:endDate
						GROUP BY p.patient_id ) ultapss
                      	INNER JOIN encounter e ON e.patient_id=ultapss.patient_id
					INNER JOIN obs o ON o.encounter_id=e.encounter_id
					WHERE o.concept_id=6306 AND o.voided=0 AND e.encounter_datetime=ultapss.encounter_datetime AND
					e.encounter_type =35 AND e.location_id=:location
                    ) conset ON conset.patient_id = inicio_real.patient_id

) activos
WHERE activos.criterio_inclusao <> ''
GROUP BY activos.patient_id
