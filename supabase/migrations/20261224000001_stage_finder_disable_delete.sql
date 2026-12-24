-- Applied as migration "stage_finder_disable_delete"
revoke execute on function public.stage_delete_assessment(text) from anon, authenticated;
