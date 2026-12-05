import main


def test_group_actions_match_the_app():
    # Keep in sync with GroupsService in apps/mobile (lib/data/services/groups/groups_service.dart).
    assert set(main._GROUP_ACTIONS) == {"create", "join", "addExpense", "deleteExpense", "settleUp", "leave"}
