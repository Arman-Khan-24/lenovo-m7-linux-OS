#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/reboot.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
static volatile sig_atomic_t stopping;
static void request_stop(int sig) { stopping=sig; }
static pid_t spawn(char *const argv[]) {
 pid_t p=fork();
 if(p==0){setsid();execv(argv[0],argv);perror(argv[0]);_exit(127);}
 return p;
}
static void terminate_owned(void) {
 /* PID 1 owns every userspace process, including detached service sessions. */
 kill(-1,SIGTERM);
 struct timespec delay={0,100000000};
 for(int i=0;i<20;i++){
  while(waitpid(-1,NULL,WNOHANG)>0){}
  nanosleep(&delay,NULL);
 }
 kill(-1,SIGKILL);
 /* Never block shutdown on a process stuck in uninterruptible kernel I/O. */
 for(int i=0;i<10;i++){
  while(waitpid(-1,NULL,WNOHANG)>0){}
  nanosleep(&delay,NULL);
 }
}

int main(int argc,char **argv){
 int test=argc==2 && !strcmp(argv[1],"--test");
 if(getpid()!=1){fprintf(stderr,"m7-init requires PID 1 in its own Linux/PID namespace\n");return 64;}
 setenv("PATH","/usr/sbin:/usr/bin:/sbin:/bin",1);setenv("HOME","/root",1);
 umask(022);setvbuf(stdout,NULL,_IONBF,0);
 struct sigaction sa={0};sa.sa_handler=request_stop;sigemptyset(&sa.sa_mask);
 sigaction(SIGTERM,&sa,NULL);sigaction(SIGINT,&sa,NULL);sigaction(SIGUSR1,&sa,NULL);
 prctl(PR_SET_CHILD_SUBREAPER,1,0,0,0);
 printf("M7 Linux PID1 started; mode=%s\n",test?"host-namespace-test":"standalone");
 char *startup[]={"/bin/sh",test?"/etc/m7/test-rcS":"/etc/m7/rcS",NULL};
 pid_t boot=spawn(startup);int status=0;
 if(boot<0){perror("fork rcS");return 70;}
 while(waitpid(boot,&status,0)<0 && errno==EINTR && !stopping){}
 if(test){terminate_owned();printf("M7 Linux PID1 test cleanup complete\n");return WIFEXITED(status)?WEXITSTATUS(status):1;}
 printf("rcS status=%d; no automatic hardware/service restart\n",status);
 if(!stopping && WIFEXITED(status) && WEXITSTATUS(status)==0){
  if(access("/etc/m7/enable-ssh",F_OK)==0){char *ssh[]={"/usr/sbin/sshd","-D","-e","-f","/etc/ssh/sshd_config",NULL};spawn(ssh);}
  /* No unauthenticated network service or GUI is enabled implicitly. */
  if(access("/etc/m7/enable-console",F_OK)==0){
   int fd=open("/dev/console",O_RDWR);
   if(fd>=0){dup2(fd,0);dup2(fd,1);dup2(fd,2);if(fd>2)close(fd);char *sh[]={"/bin/sh","-i",NULL};spawn(sh);}
  }
 }
 while(!stopping){pid_t p=waitpid(-1,&status,WNOHANG);if(p>0){printf("reaped %ld status=%d\n",(long)p,status);continue;}sleep(1);}
 printf("shutdown requested signal=%d\n",stopping);terminate_owned();sync();
 /* No reboot syscall in a namespace test. Production PID1 stays alive if shutdown fails. */
 if(reboot(stopping==SIGUSR1?RB_AUTOBOOT:RB_POWER_OFF)<0)perror("reboot/poweroff");
 for(;;)pause();
}
