#ifndef DIRCONLOOPBACKTESTSUITE_H
#define DIRCONLOOPBACKTESTSUITE_H

#include "gtest/gtest.h"

class DirconLoopbackTestSuite : public testing::Test {
public:
    void test_fakebike_dircon_server_accepts_wahoodirconbike_client();
    void test_faketreadmill_dircon_server_accepts_wahoodircontreadmill_client();
    void test_wahoodircontreadmill_creates_virtual_treadmill_when_enabled();
    void test_wahoodirconbike_updates_session_metrics();
    void test_wahoodircontreadmill_updates_session_metrics();
    void test_session_stands_still_without_data();
    void test_optional_fields_of_the_ftms_frames();
    void test_wahoodirconbike_creates_virtual_bike_when_enabled();
    void test_two_fakebike_dircon_servers_accept_two_wahoodirconbike_clients();
    void test_clients_skip_a_packet_they_do_not_accept();
};

TEST_F(DirconLoopbackTestSuite, FakeBikeDirconServerAcceptsWahooDirconBikeClient) {
    this->test_fakebike_dircon_server_accepts_wahoodirconbike_client();
}

TEST_F(DirconLoopbackTestSuite, FakeTreadmillDirconServerAcceptsWahooDirconTreadmillClient) {
    this->test_faketreadmill_dircon_server_accepts_wahoodircontreadmill_client();
}

TEST_F(DirconLoopbackTestSuite, DirconTreadmillCreatesVirtualTreadmillWhenEnabled) {
    this->test_wahoodircontreadmill_creates_virtual_treadmill_when_enabled();
}

TEST_F(DirconLoopbackTestSuite, DirconBikeCreatesVirtualBikeWhenEnabled) {
    this->test_wahoodirconbike_creates_virtual_bike_when_enabled();
}

TEST_F(DirconLoopbackTestSuite, WahooDirconBikeUpdatesSessionMetrics) {
    this->test_wahoodirconbike_updates_session_metrics();
}

TEST_F(DirconLoopbackTestSuite, WahooDirconTreadmillUpdatesSessionMetrics) {
    this->test_wahoodircontreadmill_updates_session_metrics();
}

TEST_F(DirconLoopbackTestSuite, SessionStandsStillWithoutData) {
    this->test_session_stands_still_without_data();
}

TEST_F(DirconLoopbackTestSuite, OptionalFieldsOfTheFtmsFrames) {
    this->test_optional_fields_of_the_ftms_frames();
}

TEST_F(DirconLoopbackTestSuite, TwoFakeBikeDirconServersAcceptTwoWahooDirconBikeClients) {
    this->test_two_fakebike_dircon_servers_accept_two_wahoodirconbike_clients();
}

TEST_F(DirconLoopbackTestSuite, ClientsSkipAPacketTheyDoNotAccept) {
    this->test_clients_skip_a_packet_they_do_not_accept();
}

#endif // DIRCONLOOPBACKTESTSUITE_H
