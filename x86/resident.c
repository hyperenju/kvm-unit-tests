#include "libcflat.h"
#include "processor.h"

int main(int argc, char **argv)
{
	if (!this_cpu_has_kvm()) {
		printf("KVM_ABSENT\n");
		exit(1);
	}

	printf("KVM_PRESENT\n");
	printf("RESIDENT_READY\n");

	for (;;)
		safe_halt();
}
