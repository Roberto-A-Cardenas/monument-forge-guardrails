package infracost

# Blocks pull requests whose total estimated monthly cost exceeds the
# $250/month budget for this demo. To change the threshold, edit maxMonthlyCost
# below - no other files need to change.
deny[out] {
	maxMonthlyCost := 250.0
	actualMonthlyCost := to_number(input.totalMonthlyCost)

	msg := sprintf(
		"Monthly cost budget exceeded: this plan costs $%.2f/month, which is over the $%.2f/month budget policy",
		[actualMonthlyCost, maxMonthlyCost],
	)

	out := {
		"msg": msg,
		"failed": actualMonthlyCost > maxMonthlyCost,
	}
}
