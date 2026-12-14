({
    handleActivitySaved: function () {
        $A.get('e.force:refreshView').fire();
    }
})